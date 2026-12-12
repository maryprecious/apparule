import 'dart:async' show unawaited;

import 'package:apparule/src/app/di.dart';
import 'package:apparule/src/core/l10n/l10n.dart';
import 'package:apparule/src/core/theme/app_theme.dart';
import 'package:apparule/src/features/feed/data/post_repository_fake.dart';
import 'package:apparule/src/features/feed/domain/post.dart';
import 'package:apparule/src/features/feed/presentation/post_options_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/in_memory_persistence.dart';

void main() {
  Widget harness({
    required PostRepositoryFake repository,
    required String postId,
    required String authorUsername,
    required VoidCallback onDeleted,
    bool? isAuthor,
  }) => ProviderScope(
    overrides: fakeRepositoryOverrides(
      persistenceService: InMemoryPersistenceService(),
      postRepository: repository,
    ),
    child: MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => unawaited(
                showPostOptionsSheet(
                  context,
                  postId: postId,
                  authorUsername: authorUsername,
                  isAuthor: isAuthor,
                  onDeleted: onDeleted,
                ),
              ),
              child: const Text('Open options'),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets(
    'author sees Delete post, confirms, and deletes the post (#374)',
    (tester) async {
      final repository = PostRepositoryFake(uploadDelay: Duration.zero);
      final created = await repository.createPost(
        caption: 'Author outfit to delete',
        media: const <PostMedia>[
          PostMedia(url: '/demo/outfit-w00.jpg', altText: 'Outfit'),
        ],
      );
      var deletedCalled = false;

      await tester.pumpWidget(
        harness(
          repository: repository,
          postId: created.id,
          authorUsername: created.designer.username,
          isAuthor: true,
          onDeleted: () => deletedCalled = true,
        ),
      );

      await tester.tap(find.text('Open options'));
      await tester.pumpAndSettle();

      expect(find.text('Delete post'), findsOneWidget);
      expect(find.text('Report post'), findsNothing);

      await tester.tap(find.text('Delete post'));
      await tester.pumpAndSettle();

      expect(find.text('Delete post?'), findsOneWidget);
      await tester.tap(find.text('Delete post'));
      await tester.pumpAndSettle();

      expect(deletedCalled, isTrue);
      expect(find.text('Post deleted'), findsOneWidget);
      final remaining = await repository.postsBy(created.designer.username);
      expect(remaining.map((p) => p.id), isNot(contains(created.id)));
    },
  );

  testWidgets('non-author sees Report post and not Delete post (#374)', (
    tester,
  ) async {
    final repository = PostRepositoryFake();

    await tester.pumpWidget(
      harness(
        repository: repository,
        postId: 'post-any',
        authorUsername: 'amara.designs',
        isAuthor: false,
        onDeleted: () {},
      ),
    );

    await tester.tap(find.text('Open options'));
    await tester.pumpAndSettle();

    expect(find.text('Report post'), findsOneWidget);
    expect(find.text('Delete post'), findsNothing);
  });
}
