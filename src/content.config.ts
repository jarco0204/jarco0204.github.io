// Content collections: the fields every post must have, checked at build time.
// A post with a missing or wrong field fails the build instead of rendering badly.
import { defineCollection } from 'astro:content';
import { glob } from 'astro/loaders';
import { z } from 'astro/zod';

const posts = defineCollection({
	// Each Markdown file in src/content/posts/ is one post; its file name is its URL slug.
	loader: glob({ pattern: '**/*.md', base: './src/content/posts' }),
	schema: z.object({
		title: z.string(),
		description: z.string(),
		date: z.coerce.date(),
		// Drafts show in `npm run dev` only, never in a build.
		draft: z.boolean().default(false),
	}),
});

export const collections = { posts };
