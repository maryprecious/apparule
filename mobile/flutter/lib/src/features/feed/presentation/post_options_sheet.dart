import 'package:apparule/src/core/async/run_action.dart';
import 'package:apparule/src/core/l10n/l10n.dart';
import 'package:apparule/src/core/theme/theme_extensions.dart';
import 'package:apparule/src/core/ui/button.dart';
import 'package:apparule/src/core/ui/sheet.dart';
import 'package:apparule/src/features/auth/data/auth_repository.dart';
import 'package:apparule/src/features/feed/data/post_repository.dart';
import 'package:apparule/src/features/feed/domain/report_reason.dart';
import 'package:apparule/src/features/feed/presentation/engagement_actions.dart';
import 'package:apparule/src/features/profile/data/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

final FutureProvider<String?> _viewerUsernameProvider =
    FutureProvider.autoDispose<String?>((ref) async {
      final session = ref.watch(authSessionProvider).value;
      if (session == null) return null;
      final profile = await ref.watch(profileRepositoryProvider).me();
      return profile?.username;
    });

/// The PostCard ⋯ overflow sheet (design.md §3 Popover/MenuItem context
/// "PostCard ⋯ overflow (report/share)"; web sibling `PostOptionsSheet`):
/// copy link (the MI-9 copy target — the ActionRow share button owns the
/// native sheet), author-only post deletion (F3-2 / #374), and the SOC-009
/// report flow behind it.
Future<void> showPostOptionsSheet(
  BuildContext context, {
  required String postId,
  String? authorUsername,
  bool? isAuthor,
  VoidCallback? onDeleted,
}) async {
  final l10n = context.l10n;
  final action = await Sheet.show<_PostOption>(
    context,
    title: l10n.postOptionsTitle,
    child: _OptionsMenu(authorUsername: authorUsername, isAuthor: isAuthor),
  );
  if (!context.mounted) return;
  switch (action) {
    case _PostOption.copyLink:
      await _copyPermalink(context, postId);
    case _PostOption.delete:
      final deleted = await Sheet.show<bool>(
        context,
        title: l10n.deletePostTitle,
        child: _DeletePostConfirm(postId: postId),
      );
      if ((deleted ?? false) && context.mounted) {
        onDeleted?.call();
      }
    case _PostOption.report:
      await Sheet.show<void>(
        context,
        title: l10n.reportTitle,
        child: _ReportForm(postId: postId),
      );
    case null:
      break;
  }
}

/// The public permalink (web-implementation.md §4 `/p/{post_id}`).
String postPermalink(String postId) => 'https://apparule.cuesoft.io/p/$postId';

Future<void> _copyPermalink(BuildContext context, String postId) async {
  final messenger = ScaffoldMessenger.of(context);
  final copied = context.l10n.feedShareCopied;
  await Clipboard.setData(ClipboardData(text: postPermalink(postId)));
  messenger.showSnackBar(SnackBar(content: Text(copied)));
}

enum _PostOption { copyLink, delete, report }

class _OptionsMenu extends ConsumerWidget {
  const _OptionsMenu({this.authorUsername, this.isAuthor});

  final String? authorUsername;
  final bool? isAuthor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final viewerUsername = isAuthor == null && authorUsername != null
        ? ref.watch(_viewerUsernameProvider).value
        : null;
    final canDelete =
        isAuthor ??
        (authorUsername != null &&
            viewerUsername != null &&
            viewerUsername == authorUsername);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _MenuRow(
          label: l10n.postOptionsCopyLink,
          icon: LucideIcons.copy,
          onTap: () => Navigator.of(context).pop(_PostOption.copyLink),
        ),
        if (canDelete)
          _MenuRow(
            label: l10n.postOptionsDelete,
            icon: LucideIcons.trash2,
            destructive: true,
            onTap: () => Navigator.of(context).pop(_PostOption.delete),
          )
        else
          _MenuRow(
            label: l10n.postOptionsReport,
            icon: LucideIcons.flag,
            destructive: true,
            onTap: () => Navigator.of(context).pop(_PostOption.report),
          ),
      ],
    );
  }
}

/// F3-2 (#374) author delete confirmation sheet — routes through the CLASS 1
/// `EngagementActions.deletePost` façade inside `runAction` so every surface
/// re-derives and failures toast cleanly.
class _DeletePostConfirm extends ConsumerStatefulWidget {
  const _DeletePostConfirm({required this.postId});

  final String postId;

  @override
  ConsumerState<_DeletePostConfirm> createState() => _DeletePostConfirmState();
}

class _DeletePostConfirmState extends ConsumerState<_DeletePostConfirm> {
  bool _submitting = false;

  Future<void> _confirm() async {
    if (_submitting) return;
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final deletedToast = l10n.deletePostSuccessToast;
    setState(() => _submitting = true);
    final ok = await runAction(
      context,
      () => ref
          .read(engagementActionsProvider.notifier)
          .deletePost(widget.postId),
      failureText: l10n.deletePostFailedToast,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      messenger.showSnackBar(SnackBar(content: Text(deletedToast)));
      navigator.pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final typography = theme.extension<AppTypography>()!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.deletePostBody,
          style: typography.body14.copyWith(color: colors.text2),
        ),
        const SizedBox(height: 16),
        Button(
          label: l10n.deletePostConfirm,
          kind: ButtonKind.destructive,
          loading: _submitting,
          expand: true,
          onPressed: _submitting ? null : _confirm,
        ),
        const SizedBox(height: 8),
        Button(
          label: l10n.deletePostCancel,
          kind: ButtonKind.quiet,
          expand: true,
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// MenuItem's mobile rows-in-Sheet variant (design.md §8.2b Popover /
/// MenuItem: "desktop popover / mobile rows-in-Sheet").
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.label,
    required this.icon,
    required this.onTap,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final typography = theme.extension<AppTypography>()!;
    final tint = destructive ? colors.error : colors.text;

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20, color: tint),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: typography.body14.copyWith(color: tint),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The SOC-009 report form — reason starts unpicked and the destructive
/// CTA stays disabled until one is deliberately chosen (the danger-ladder
/// arming contract, CLASS 5; web `disabled={!reason}` parity).
class _ReportForm extends ConsumerStatefulWidget {
  const _ReportForm({required this.postId});

  final String postId;

  @override
  ConsumerState<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends ConsumerState<_ReportForm> {
  final TextEditingController _detail = TextEditingController();
  ReportReason? _reason;
  bool _submitting = false;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  String _reasonLabel(ReportReason reason) {
    final l10n = context.l10n;
    return switch (reason) {
      ReportReason.spam => l10n.reportReasonSpam,
      ReportReason.inappropriate => l10n.reportReasonInappropriate,
      ReportReason.counterfeit => l10n.reportReasonCounterfeit,
      ReportReason.harassment => l10n.reportReasonHarassment,
      ReportReason.other => l10n.reportReasonOther,
    };
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _submitting) return;
    final l10n = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sent = l10n.reportSentToast;
    setState(() => _submitting = true);
    final ok = await runAction(
      context,
      () => ref
          .read(postRepositoryProvider)
          .reportPost(
            widget.postId,
            reason,
            detail: _detail.text.trim().isEmpty ? null : _detail.text.trim(),
          ),
      failureText: l10n.reportFailedToast,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      messenger.showSnackBar(SnackBar(content: Text(sent)));
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final radii = theme.extension<AppRadii>()!;
    final typography = theme.extension<AppTypography>()!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.reportReasonLabel,
          style: typography.body14.copyWith(
            fontWeight: FontWeight.w600,
            color: colors.text,
          ),
        ),
        const SizedBox(height: 8),
        for (final reason in ReportReason.values)
          Semantics(
            button: true,
            selected: _reason == reason,
            child: InkWell(
              onTap: () => setState(() => _reason = reason),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: <Widget>[
                    Icon(
                      _reason == reason
                          ? LucideIcons.circleCheck
                          : LucideIcons.circle,
                      size: 20,
                      color: _reason == reason ? colors.text : colors.text2,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _reasonLabel(reason),
                        style: typography.body14.copyWith(color: colors.text),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _detail,
          maxLength: 500,
          style: typography.body14.copyWith(color: colors.text),
          decoration: InputDecoration(
            hintText: l10n.reportDetailHint,
            hintStyle: typography.body14.copyWith(color: colors.text2),
            counterText: '',
            isDense: true,
            filled: true,
            fillColor: colors.bgElev,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(radii.card),
              borderSide: BorderSide(color: colors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(radii.card),
              borderSide: BorderSide(color: colors.border),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Button(
          label: l10n.reportSubmit,
          kind: ButtonKind.destructive,
          loading: _submitting,
          expand: true,
          // Born disarmed: no reason, no report (CLASS 5).
          onPressed: _reason == null ? null : _submit,
        ),
        const SizedBox(height: 8),
        Button(
          label: l10n.reportBack,
          kind: ButtonKind.quiet,
          expand: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
