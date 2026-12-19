export type SkillLevel = 'Proficient' | 'PreviouslyUsed' | 'Learning'

export interface Skill {
    name: string
    level: SkillLevel
}

export interface Category {
    id: string
    label: string
    skills: Skill[]
}

export interface SkillGroup {
    level: SkillLevel
    skills: Skill[]
}

export const skillCategories: Category[] = [
    {
        id: 'languages',
        label: 'Languages',
        skills: [
            { name: 'HTML5', level: 'Proficient' },
            { name: 'CSS3', level: 'Proficient' },
            { name: 'JavaScript', level: 'Proficient' },
            { name: 'TypeScript', level: 'Proficient' },
            { name: 'C', level: 'Proficient' },
            { name: 'C++', level: 'Proficient' },
            { name: 'C#', level: 'Proficient' },
            { name: 'Python', level: 'Proficient' },
            { name: 'SQL', level: 'Proficient' },
            { name: 'Bun', level: 'Proficient' },
            { name: 'Node.js', level: 'Proficient' },
            { name: 'ASP.NET', level: 'PreviouslyUsed' },
            { name: 'PHP', level: 'PreviouslyUsed' },
            { name: 'GLSL', level: 'PreviouslyUsed' },
            { name: 'OpenGL', level: 'PreviouslyUsed' },
            { name: 'Ruby', level: 'PreviouslyUsed' },
            { name: 'Java', level: 'PreviouslyUsed' },
            { name: 'R', level: 'PreviouslyUsed' },
            { name: 'Assembly', level: 'PreviouslyUsed' },
        ],
    },
    {
        id: 'frameworks',
        label: 'Frameworks',
        skills: [
            { name: 'Astro', level: 'Proficient' },
            { name: 'React.js', level: 'Proficient' },
            { name: 'Sass', level: 'Proficient' },
            { name: 'TailwindCSS', level: 'Proficient' },
            { name: 'Bootstrap', level: 'PreviouslyUsed' },
            { name: 'Flask', level: 'PreviouslyUsed' },
            { name: 'Laravel', level: 'PreviouslyUsed' },
            { name: 'Express.js', level: 'PreviouslyUsed' },
            { name: 'Vue.js', level: 'PreviouslyUsed' },
            { name: 'Angular.js', level: 'PreviouslyUsed' },
        ],
    },
    {
        id: 'ml-data-science',
        label: 'ML & Data Science',
        skills: [
            { name: 'PyTorch', level: 'Proficient' },
            { name: 'TensorFlow', level: 'Proficient' },
            { name: 'Pandas', level: 'Proficient' },
            { name: 'NumPy', level: 'Proficient' },
            { name: 'Matplotlib', level: 'Proficient' },
            { name: 'Hugging Face', level: 'Proficient' },
        ],
    },
    {
        id: 'databases',
        label: 'Databases',
        skills: [
            { name: 'PostgreSQL', level: 'Proficient' },
            { name: 'MySQL', level: 'Proficient' },
            { name: 'MongoDB', level: 'Proficient' },
            { name: 'Redis', level: 'Proficient' },
            { name: 'SQLite', level: 'Proficient' },
            { name: 'MariaDB', level: 'Proficient' },
        ],
    },
    {
        id: 'design',
        label: 'Design',
        skills: [
            { name: 'Figma', level: 'Proficient' },
            { name: 'Blender', level: 'Proficient' },
            { name: 'Fusion 360', level: 'Proficient' },
            { name: 'Onshape', level: 'PreviouslyUsed' },
        ],
    },
    {
        id: 'devops-ci',
        label: 'DevOps & CI',
        skills: [
            { name: 'Docker', level: 'Proficient' },
            { name: 'Kubernetes', level: 'Proficient' },
            { name: 'Git', level: 'Proficient' },
            { name: 'FluxCD', level: 'Proficient' },
            { name: 'Dependabot', level: 'Proficient' },
            { name: 'GitHub', level: 'Proficient' },
            { name: 'GitHub Actions', level: 'Proficient' },
            { name: 'GitLab', level: 'Proficient' },
            { name: 'GitLab CI', level: 'Proficient' },
            { name: 'Grafana', level: 'Proficient' },
            { name: 'Prometheus', level: 'Proficient' },
            { name: 'Jenkins', level: 'PreviouslyUsed' },
        ],
    },
    {
        id: 'tools',
        label: 'Tools',
        skills: [
            { name: 'Linux', level: 'Proficient' },
            { name: 'Visual Studio', level: 'Proficient' },
            { name: 'VS Code', level: 'Proficient' },
            { name: 'VSCodium', level: 'Proficient' },
            { name: 'Vim', level: 'Proficient' },
            { name: 'Neovim', level: 'Proficient' },
            { name: 'Zen Browser', level: 'Proficient' },
            { name: 'Tor', level: 'Proficient' },
            { name: 'Arc', level: 'PreviouslyUsed' },
            { name: 'Google Chrome', level: 'PreviouslyUsed' },
            { name: 'Firefox', level: 'PreviouslyUsed' },
        ],
    },
    {
        id: 'web',
        label: 'Web',
        skills: [
            { name: 'Caddy', level: 'Proficient' },
            { name: 'Nginx', level: 'Proficient' },
            { name: 'Vite', level: 'Proficient' },
            { name: 'Cloudflare', level: 'Proficient' },
            { name: 'Apache', level: 'PreviouslyUsed' },
            { name: 'Webpack', level: 'PreviouslyUsed' },
            { name: 'Vercel', level: 'PreviouslyUsed' },
            { name: 'Netlify', level: 'PreviouslyUsed' },
        ],
    },
    {
        id: 'scripting',
        label: 'Scripting',
        skills: [
            { name: 'Bash', level: 'Proficient' },
            { name: 'Batch', level: 'Proficient' },
            { name: 'PowerShell', level: 'Proficient' },
            { name: 'VBScript', level: 'Proficient' },
            { name: 'Scratch', level: 'Proficient' },
        ],
    },
    {
        id: 'game-dev',
        label: 'Game Development',
        skills: [
            { name: 'Unity', level: 'Proficient' },
            { name: 'Unreal Engine', level: 'Proficient' },
            { name: 'Godot', level: 'Proficient' },
        ],
    },
    {
        id: 'cloud',
        label: 'Cloud Services',
        skills: [
            { name: 'Hetzner', level: 'Proficient' },
            { name: 'Oracle Cloud', level: 'Proficient' },
            { name: 'Google Cloud', level: 'PreviouslyUsed' },
            { name: 'AWS', level: 'PreviouslyUsed' },
            { name: 'Microsoft Azure', level: 'PreviouslyUsed' },
        ],
    },
]

export const levelOrder: SkillLevel[] = [
    'Proficient',
    'PreviouslyUsed',
    'Learning',
]

export const levelLabels: Record<SkillLevel, string> = {
    Proficient: 'Currently Using',
    PreviouslyUsed: 'Previously Used',
    Learning: 'Learning',
}

export function groupSkills(skills: Skill[]): SkillGroup[] {
    return levelOrder
        .map((level) => ({
            level,
            skills: skills.filter((skill) => skill.level === level),
        }))
        .filter((group) => group.skills.length > 0)
}

export function skillCountLabel(count: number): string {
    return `${count} ${count === 1 ? 'skill' : 'skills'}`
}
