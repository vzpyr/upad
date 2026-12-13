- Never write comments.
- Always format.
- Commit with concise fully lowercase one line "type(scope): description" comments.
- Maintain a bare minimum gitignore, sorted using LC_ALL=C, only containing what can truly exist.
- Always use latest libraries, unless they cause conflicts.
- Never add any migration code. Breaking changes are wanted.
- Always adhere to the DESIGN.md.
- Always adhere to the STRINGS.md.

If you run into any gaps or edge cases without a straightforward answer, whether during planning, implementation, or debugging, stop immediately and ask rather than guessing or pushing through with low effort. This applies across all scopes, including bugs in the Rust host, UI/appearance choices, or architectural decisions that need to be locked in.
