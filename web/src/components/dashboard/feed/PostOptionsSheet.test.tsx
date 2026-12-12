// F3-2 (#373): PostOptionsSheet shows Delete post (with confirmation) for
// the post's author and Report post for non-authors.
import { beforeEach, describe, expect, it, vi } from "vitest";
import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import type { Post } from "@/models";

const useAuthMock = vi.fn();
vi.mock("@/auth/AuthContext", () => ({
  useAuth: () => useAuthMock(),
}));

const removeMock = vi.fn();
vi.mock("@/models/repositories/posts-repo", () => ({
  postsRepo: {
    remove: (...args: unknown[]) => removeMock(...args),
  },
}));

vi.mock("@/controllers/use-moderation", () => ({
  useReport: () => ({ submitting: false, fileReport: vi.fn() }),
}));

import { PostOptionsSheet } from "./PostOptionsSheet";
import { ToastProvider } from "../toast-context";

const samplePost: Post = {
  id: "post-author-1",
  designer: {
    id: "des-amara",
    username: "amara.designs",
    display_name: "Amara Designs",
    avatar_url: null,
    verified: true,
  },
  caption: "Aso oke kaftan",
  style_tags: ["aso-oke"],
  base_price_cents: 5_000_000,
  currency: "NGN",
  turnaround_days: 10,
  media: [
    {
      id: "m1",
      post_id: "post-author-1",
      url: "/demo/outfit-w00.jpg",
      position: 0,
      alt_text: "Kaftan",
      width: 1024,
      height: 1280,
    },
  ],
  like_count: 12,
  comment_count: 1,
  liked: false,
  saved: false,
  created_at: new Date().toISOString(),
};

beforeEach(() => {
  useAuthMock.mockReset();
  removeMock.mockReset();
});

describe("PostOptionsSheet — F3-2 author delete (#373)", () => {
  it("shows Delete post for the author and deletes after confirmation", async () => {
    useAuthMock.mockReturnValue({
      status: "signed_in",
      account: { username: "amara.designs", display_name: "Amara Designs" },
    });
    removeMock.mockResolvedValue(undefined);
    const onDeleted = vi.fn();
    const onOpenChange = vi.fn();

    render(
      <ToastProvider>
        <PostOptionsSheet
          post={samplePost}
          onOpenChange={onOpenChange}
          onDeleted={onDeleted}
        />
      </ToastProvider>,
    );

    expect(
      screen.getByRole("menuitem", { name: "Delete post" }),
    ).toBeInTheDocument();
    expect(
      screen.queryByRole("menuitem", { name: "Report post" }),
    ).not.toBeInTheDocument();

    fireEvent.click(screen.getByRole("menuitem", { name: "Delete post" }));
    expect(screen.getByText("Delete post?")).toBeInTheDocument();

    fireEvent.click(screen.getByTestId("confirm-delete-post"));

    await waitFor(() => {
      expect(removeMock).toHaveBeenCalledWith("post-author-1");
      expect(onDeleted).toHaveBeenCalledWith("post-author-1");
      expect(onOpenChange).toHaveBeenCalledWith(false);
    });
  });

  it("shows Report post (not Delete post) for non-authors", () => {
    useAuthMock.mockReturnValue({
      status: "signed_in",
      account: { username: "kiki.adeyemi", display_name: "Kiki Adeyemi" },
    });

    render(
      <ToastProvider>
        <PostOptionsSheet post={samplePost} onOpenChange={vi.fn()} />
      </ToastProvider>,
    );

    expect(
      screen.getByRole("menuitem", { name: "Report post" }),
    ).toBeInTheDocument();
    expect(
      screen.queryByRole("menuitem", { name: "Delete post" }),
    ).not.toBeInTheDocument();
  });

  it("keeps sheet open and skips onDeleted if DELETE fails", async () => {
    useAuthMock.mockReturnValue({
      status: "signed_in",
      account: { username: "amara.designs", display_name: "Amara Designs" },
    });
    removeMock.mockRejectedValue(new Error("server_error"));
    const onDeleted = vi.fn();
    const onOpenChange = vi.fn();

    render(
      <ToastProvider>
        <PostOptionsSheet
          post={samplePost}
          onOpenChange={onOpenChange}
          onDeleted={onDeleted}
        />
      </ToastProvider>,
    );

    fireEvent.click(screen.getByRole("menuitem", { name: "Delete post" }));
    fireEvent.click(screen.getByTestId("confirm-delete-post"));

    await waitFor(() => {
      expect(removeMock).toHaveBeenCalledWith("post-author-1");
      expect(screen.getByText("Couldn't delete the post")).toBeInTheDocument();
    });
    expect(onDeleted).not.toHaveBeenCalled();
    expect(onOpenChange).not.toHaveBeenCalledWith(false);
  });
});
