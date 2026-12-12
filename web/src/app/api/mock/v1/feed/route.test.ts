// Route-handler contract: envelope shapes + pagination over the mock store.
import { beforeEach, describe, expect, it } from "vitest";
import { resetStore } from "@/mocks/store";
import { GET as getFeed } from "./route";
import { GET as getExplore } from "../explore/route";
import { GET as getProfilePosts } from "../profiles/[username]/posts/route";
import { DELETE as deletePost, GET as getPost } from "../posts/[id]/route";
import { POST as createPost } from "../posts/route";

beforeEach(() => {
  resetStore();
});

describe("GET /api/mock/v1/feed", () => {
  it("returns a cursor page of posts for the signed-in test user", async () => {
    const res = await getFeed(new Request("http://test/api/mock/v1/feed"));
    expect(res.status).toBe(200);
    const body = await res.json();
    expect(Array.isArray(body.items)).toBe(true);
    expect(body.items.length).toBeGreaterThan(0);
    expect(body).toHaveProperty("next_cursor");
  });

  it("paginates with ?limit and next_cursor", async () => {
    const res1 = await getFeed(
      new Request("http://test/api/mock/v1/feed?limit=2"),
    );
    const page1 = await res1.json();
    expect(page1.items).toHaveLength(2);
    expect(page1.next_cursor).not.toBeNull();

    const res2 = await getFeed(
      new Request(
        `http://test/api/mock/v1/feed?limit=2&cursor=${page1.next_cursor}`,
      ),
    );
    const page2 = await res2.json();
    expect(page2.items[0].id).not.toBe(page1.items[0].id);
  });
});

describe("error envelope", () => {
  it("returns the snake_case envelope for unknown resources", async () => {
    const res = await getPost(
      new Request("http://test/api/mock/v1/posts/nope"),
      { params: Promise.resolve({ id: "nope" }) },
    );
    expect(res.status).toBe(404);
    const body = await res.json();
    expect(body.error.code).toBe("not_found");
    expect(typeof body.error.message).toBe("string");
  });
});

describe("DELETE /api/mock/v1/posts/[id] — F3-2 (#373)", () => {
  it("lets the author delete their post and removes it from feed, explore, and profile", async () => {
    const createdRes = await createPost(
      new Request("http://test/api/mock/v1/posts", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-mock-actor": "amara.designs",
        },
        body: JSON.stringify({
          caption: "Temporary outfit for delete test",
          style_tags: ["ankara"],
          base_price_cents: 4_500_000,
          turnaround_days: 7,
          media: [{ url: "/demo/outfit-w00.jpg", alt_text: "Outfit" }],
        }),
      }),
    );
    expect(createdRes.status).toBe(201);
    const created = (await createdRes.json()) as { id: string };

    // Non-author cannot delete it (403 forbidden).
    const forbiddenRes = await deletePost(
      new Request(`http://test/api/mock/v1/posts/${created.id}`, {
        method: "DELETE",
        headers: { "x-mock-actor": "kiki.adeyemi" },
      }),
      { params: Promise.resolve({ id: created.id }) },
    );
    expect(forbiddenRes.status).toBe(403);

    // Author deletes it (204 No Content).
    const delRes = await deletePost(
      new Request(`http://test/api/mock/v1/posts/${created.id}`, {
        method: "DELETE",
        headers: { "x-mock-actor": "amara.designs" },
      }),
      { params: Promise.resolve({ id: created.id }) },
    );
    expect(delRes.status).toBe(204);

    // Gone from permalink, feed, explore, and profile.
    const afterGet = await getPost(
      new Request(`http://test/api/mock/v1/posts/${created.id}`),
      { params: Promise.resolve({ id: created.id }) },
    );
    expect(afterGet.status).toBe(404);

    const feedBody = (await (
      await getFeed(new Request("http://test/api/mock/v1/feed?limit=50"))
    ).json()) as { items: { id: string }[] };
    expect(feedBody.items.map((p) => p.id)).not.toContain(created.id);

    const exploreBody = (await (
      await getExplore(new Request("http://test/api/mock/v1/explore?limit=50"))
    ).json()) as { items: { id: string }[] };
    expect(exploreBody.items.map((p) => p.id)).not.toContain(created.id);

    const profileBody = (await (
      await getProfilePosts(
        new Request(
          "http://test/api/mock/v1/profiles/amara.designs/posts?limit=50",
        ),
        { params: Promise.resolve({ username: "amara.designs" }) },
      )
    ).json()) as { items: { id: string }[] };
    expect(profileBody.items.map((p) => p.id)).not.toContain(created.id);
  });
});
