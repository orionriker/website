import { defineCollection } from 'astro:content'
import { glob } from 'astro/loaders'
import { z } from 'astro/zod'

const projects = defineCollection({
    loader: glob({ pattern: '**/*.{md,mdx}', base: './src/content/projects' }),
    schema: ({ image }) =>
        z.object({
            title: z.string(),
            description: z.string(),
            note: z.string().optional(),
            cover: image(),
            coverAlt: z.string(),
            coverSlides: z.array(image()).default([]),
            coverKicker: z.string().optional(),
            coverTagline: z.string().optional(),
            tags: z.array(z.string()).default([]),
            repo: z.string().url().optional(),
            live: z.string().url().optional(),
            order: z.number(),
        }),
})

export const collections = { projects }
