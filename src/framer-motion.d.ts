// src/framer-motion.d.ts
declare module 'framer-motion' {
    import { ComponentType } from 'preact'

    export const motion: any
    export const m: any
    export const AnimatePresence: ComponentType<any>
    export const LazyMotion: ComponentType<any>
    export const domMax: any
    export const useReducedMotion: () => boolean | null
    export type Variants = any
}
