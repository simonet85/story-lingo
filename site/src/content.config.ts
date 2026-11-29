import { defineCollection, z } from 'astro:content';
import { glob } from 'astro/loaders';

const docs = defineCollection({
  loader: glob({ pattern: '{guide,tech}/*.md', base: '../docs' }),
  schema: z.object({
    title: z.string().max(70),
    description: z.string().max(180),
    section: z.enum(['guide', 'tech']),
    order: z.number().int().nonnegative(),
    draft: z.boolean().default(false),
  }),
});

export const collections = { docs };