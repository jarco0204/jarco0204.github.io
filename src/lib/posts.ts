import { getCollection, type CollectionEntry } from 'astro:content';

export type Post = CollectionEntry<'posts'>;

// Posts to show, newest first. Drafts are included in dev, left out of builds.
export async function getPosts(): Promise<Post[]> {
	const posts = await getCollection('posts', ({ data }) => !import.meta.env.PROD || !data.draft);
	return posts.sort((a, b) => b.data.date.getTime() - a.data.date.getTime());
}

// Dates as YYYY-MM-DD. Front-matter dates are parsed as UTC, so format in UTC too.
export function formatDate(date: Date): string {
	return date.toISOString().slice(0, 10);
}
