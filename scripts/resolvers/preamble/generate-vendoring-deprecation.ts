import type { TemplateContext } from '../types';

export function generateVendoringDeprecation(ctx: TemplateContext): string {
  return `If \`VENDORED_BUTTERBUILD\` is \`yes\`, warn once via AskUserQuestion unless \`~/.butterbuild/.vendoring-warned-$SLUG\` exists:

> This project has butterbuild vendored in \`.claude/skills/butterbuild/\`. Vendoring is deprecated.
> Migrate to team mode?

Options:
- A) Yes, migrate to team mode now
- B) No, I'll handle it myself

If A:
1. Run \`git rm -r .claude/skills/butterbuild/\`
2. Run \`echo '.claude/skills/butterbuild/' >> .gitignore\`
3. Run \`${ctx.paths.binDir}/butterbuild-team-init required\` (or \`optional\`)
4. Run \`git add .claude/ .gitignore CLAUDE.md && git commit -m "chore: migrate butterbuild from vendored to team mode"\`
5. Tell the user: "Done. Each developer now runs: \`cd ~/.claude/skills/butterbuild && ./setup --team\`"

If B: say "OK, you're on your own to keep the vendored copy up to date."

Always run (regardless of choice):
\`\`\`bash
eval "$(${ctx.paths.binDir}/butterbuild-slug 2>/dev/null)" 2>/dev/null || true
touch ~/.butterbuild/.vendoring-warned-\${SLUG:-unknown}
\`\`\`

If marker exists, skip.`;
}
