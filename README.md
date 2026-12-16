# Launchpad
My personal collection of Docker starter stacks. Pick a branch, clone, and go.

## Stacks

| Branch | Stack | What it is |
|---|---|---|
| [`odoo-19`](https://github.com/hereliesadvaith/Launchpad/tree/odoo-19) | Odoo 19 + PostgreSQL 15 | Dev stack running Odoo from a source checkout, with Enterprise and custom addons mounted |

## Using a stack

Each branch is independent (no shared history) and has its own README with setup steps.

```bash
git clone -b <branch> https://github.com/hereliesadvaith/Launchpad.git <folder>
```

For example:

```bash
git clone -b odoo-19 https://github.com/hereliesadvaith/Launchpad.git Odoo19
```
