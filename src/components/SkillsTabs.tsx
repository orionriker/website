import { useEffect, useRef, useState } from 'preact/hooks'
import { AnimatePresence, LazyMotion, m, useReducedMotion } from 'motion/react'
import {
    groupSkills,
    levelLabels,
    skillCategories,
    type SkillLevel,
} from '../data/skills'

const easeOutQuint: [number, number, number, number] = [0.22, 1, 0.36, 1]

const emojiPalette = [
    '✨',
    '⚡',
    '🚀',
    '🧠',
    '🔥',
    '💡',
    '🎯',
    '🛠️',
    '🌐',
    '📦',
    '🎨',
    '⚙️',
    '🧩',
    '☁️',
    '💻',
    '⭐',
]

interface BurstEmoji {
    id: number
    emoji: string
    x: number
    y: number
    rotate: number
}

let burstId = 0

function randomRange(min: number, max: number) {
    return min + Math.random() * (max - min)
}

function createEmojiBurst(): BurstEmoji[] {
    const pool = [...emojiPalette]
    const angles = [0, 90, 180, 270]

    return angles.map((baseAngle) => {
        const emoji = pool.splice(Math.floor(Math.random() * pool.length), 1)[0]
        const angle = ((baseAngle + randomRange(-14, 14)) * Math.PI) / 180
        const horizontal = randomRange(68, 92)
        const vertical = randomRange(26, 38)

        return {
            id: burstId++,
            emoji,
            x: Math.sin(angle) * horizontal,
            y: -Math.cos(angle) * vertical,
            rotate: randomRange(-18, 18),
        }
    })
}

interface SkillPillProps {
    name: string
    level: SkillLevel
    reducedMotion: boolean | null
}

function SkillPill({ name, level, reducedMotion }: SkillPillProps) {
    const [hovered, setHovered] = useState(false)
    const [burst, setBurst] = useState<BurstEmoji[]>([])
    const canAnimate = !reducedMotion

    const stopHover = () => {
        setHovered(false)
        setBurst((current) => (current.length > 0 ? [] : current))
    }

    return (
        <m.li
            initial={false}
            class="skill-chip"
            data-level={level}
            onPointerEnter={(event: PointerEvent) => {
                if (event.pointerType === 'touch' || !canAnimate) return
                setHovered(true)
                setBurst(createEmojiBurst())
            }}
            onPointerLeave={stopHover}
            onPointerCancel={stopHover}
            animate={{ scale: hovered && canAnimate ? 1.04 : 1 }}
            transition={
                canAnimate
                    ? {
                          type: 'spring',
                          stiffness: 420,
                          damping: 26,
                          mass: 0.7,
                      }
                    : { duration: 0 }
            }
        >
            <AnimatePresence>
                {hovered &&
                    canAnimate &&
                    burst.map((item, index) => (
                        <m.span
                            key={item.id}
                            aria-hidden="true"
                            class="skill-emoji"
                            initial={{
                                opacity: 0,
                                scale: 0.35,
                                x: 0,
                                y: 0,
                                rotate: 0,
                            }}
                            animate={{
                                opacity: [0, 1, 1, 0],
                                scale: [0.35, 1, 1, 0.85],
                                x: item.x,
                                y: item.y,
                                rotate: item.rotate,
                            }}
                            exit={{
                                opacity: 0,
                                scale: 0.5,
                                transition: {
                                    duration: reducedMotion ? 0 : 0.12,
                                    ease: 'easeOut',
                                },
                            }}
                            transition={{
                                duration: 0.7,
                                delay: 0.08 + index * 0.045,
                                ease: 'easeOut',
                                times: [0, 0.16, 0.6, 1],
                            }}
                        >
                            {item.emoji}
                        </m.span>
                    ))}
            </AnimatePresence>
            {name}
        </m.li>
    )
}

export default function SkillsTabs() {
    const [activeTab, setActiveTab] = useState(skillCategories[0].id)
    const [hydrated, setHydrated] = useState(false)
    const [scrollEdges, setScrollEdges] = useState({
        left: false,
        right: true,
    })
    const navListRef = useRef<HTMLUListElement>(null)
    const reducedMotion = useReducedMotion()

    const updateScrollEdges = () => {
        const el = navListRef.current
        if (!el) return

        const left = el.scrollLeft > 4
        const right = el.scrollLeft < el.scrollWidth - el.clientWidth - 4

        setScrollEdges((prev) =>
            prev.left === left && prev.right === right ? prev : { left, right }
        )
    }

    useEffect(() => {
        setHydrated(true)
        updateScrollEdges()
        window.addEventListener('resize', updateScrollEdges)
        return () => window.removeEventListener('resize', updateScrollEdges)
    }, [])

    const currentCategory =
        skillCategories.find((category) => category.id === activeTab) ??
        skillCategories[0]
    const groupedSkills = currentCategory
        ? groupSkills(currentCategory.skills)
        : []

    return (
        <LazyMotion
            features={() =>
                import('@lib/motion-features').then((m) => m.default)
            }
            strict
        >
            <div class="skill-layout">
                <div class="skill-nav-wrap">
                    <nav
                        class="skill-nav"
                        aria-label="Skill categories"
                        data-scroll-left={scrollEdges.left ? 'true' : 'false'}
                        data-scroll-right={scrollEdges.right ? 'true' : 'false'}
                    >
                        <ul
                            class="skill-nav-list"
                            ref={navListRef}
                            onScroll={updateScrollEdges}
                        >
                            {skillCategories.map((category) => {
                                const isActive = activeTab === category.id

                                return (
                                    <li key={category.id}>
                                        <button
                                            type="button"
                                            class="skill-nav-btn"
                                            aria-pressed={isActive}
                                            onClick={() =>
                                                setActiveTab(category.id)
                                            }
                                        >
                                            {isActive && (
                                                <m.span
                                                    layoutId="skill-nav-active"
                                                    class="skill-nav-marker"
                                                    transition={{
                                                        duration: reducedMotion
                                                            ? 0
                                                            : 0.2,
                                                        ease: easeOutQuint,
                                                    }}
                                                />
                                            )}
                                            <span class="skill-nav-label">
                                                {category.label}
                                            </span>
                                            <span class="skill-nav-count">
                                                {category.skills.length}
                                            </span>
                                        </button>
                                    </li>
                                )
                            })}
                        </ul>
                    </nav>
                </div>

                <div class="skill-pane">
                    <m.div
                        key={activeTab}
                        initial={
                            hydrated && !reducedMotion
                                ? { opacity: 0, y: 8 }
                                : false
                        }
                        animate={{ opacity: 1, y: 0 }}
                        transition={{
                            duration: reducedMotion ? 0 : 0.2,
                            ease: easeOutQuint,
                        }}
                    >
                        {groupedSkills.map((group) => (
                            <div key={group.level} class="skill-group">
                                <p class="skill-level-label">
                                    {levelLabels[group.level]}
                                </p>
                                <ul class="skill-chip-list">
                                    {group.skills.map((skill) => (
                                        <SkillPill
                                            key={skill.name}
                                            name={skill.name}
                                            level={skill.level}
                                            reducedMotion={reducedMotion}
                                        />
                                    ))}
                                </ul>
                            </div>
                        ))}
                    </m.div>
                </div>
            </div>
        </LazyMotion>
    )
}
