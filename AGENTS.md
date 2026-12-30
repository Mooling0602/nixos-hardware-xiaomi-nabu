# Contributor and agent rules

## Documentation

- Write code comments, option descriptions, commit messages and primary documentation in English.
- Keep this file for coding and collaboration rules. Keep `CONTEXT.md` short: current architecture, pinned inputs, evidence, decisions and open risks. Neither file needs a translation.
- Write other documents for users and developers. Update the English original and its Simplified Chinese `<name>.zh.md` translation together, including examples, links, limitations and test results. Link the two versions. Do not add other locales unless requested.
- Do not keep task briefs, agent transcripts or private machine details in project documents.

## Nix and hardware changes

- Format Nix with `nixfmt`. Use English names, standard NixOS options and small modules. Explain hardware constraints rather than restating code.
- Prefer `lib.mkDefault` for overridable scalars. Merge lists normally. Avoid `mkForce`, global overlays, impure host probes and references to sibling checkouts.
- Keep device requirements separate from host policy. Make unproven workarounds opt-in and describe their scope, failure signs, retest and removal conditions.
- Pin sources. Check licenses and attribution before reusing code or distributing firmware. Never commit blobs, credentials, private paths or raw device logs.
- Check syntax and run the branch’s offline evaluation after changes. Test defaults and overrides. Distinguish evaluation, cached outputs, builds, boot and individual hardware tests.
- Stay within the assigned worktree. Do not stage, commit, push, publish, run large builds, modify boot media or activate a system without explicit permission. Drafting a commit message grants no such permission.

## Commits

Use [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/) on project branches. Follow the receiving repository’s current conventions for upstream contributions.

```text
<type>[(scope)][!]: <description>

[body]

[footer(s)]
```

- Use `feat` for features, `fix` for fixes, or `build`, `ci`, `docs`, `refactor`, `style`, `test` or `chore` as appropriate. Prefer component scopes such as `kernel`, `firmware`, `initrd`, `wifi` or `audio`. Use `nabu` for device-wide changes.
- Write an imperative subject, one space after the colon and no final period. Aim for 50 characters including the prefix, preferably no more than 72.
- Separate optional sections with blank lines. Explain why. Mark breaking changes with `!` before the colon or a `BREAKING CHANGE:` footer and explain migration.
- Break at natural semantic boundaries. Treat 72 to 80 characters as a guide, not a hard wrap. Keep each list item, URL, path, identifier and Git trailer intact. Use normal Markdown paragraphs for PR descriptions.

Examples: `feat(nabu): add a hardware profile`, `fix(wifi): skip unloaded drivers`, `build(kernel): update the source pin`, `docs: explain firmware setup`.
