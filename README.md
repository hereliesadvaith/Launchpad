# Odoo 19 — Docker dev stack

Local development stack for **Odoo 19** run from source, with Enterprise and custom addons, on **PostgreSQL 15**.

Unlike the official `odoo` image (which installs the packaged release), this image only provides the runtime: Odoo's source is a git checkout mounted into the container, so you can switch commits, patch core, and debug directly.

## What's in the stack

| Service | Image | Notes |
|---|---|---|
| `db` | `postgres:15` | Healthchecked; Odoo waits for it |
| `odoo` | `odoo19:local` (built from `Dockerfile`) | Debian 12, Python 3.11, patched wkhtmltopdf, rtlcss |

Why Postgres 15: Debian 12 ships `postgresql-client` 15, and `pg_dump` can't dump a newer server. Matching versions keeps database backup/duplicate working from the database manager. Odoo 19 supports PostgreSQL 13 or later.

The Odoo container runs as a non-root user with your host UID/GID, so files it writes to `data/` stay owned by you.

## Layout

```
.
├── Dockerfile            # runtime image: system deps + Python venv from requirements.txt
├── docker-compose.yml
├── odoo.conf             # mounted read-only at /etc/odoo/odoo.conf
├── .env.example          # copy to .env
├── packages/             # local .deb files installed at build time (ignored by git)
├── data/                 # postgres data + Odoo filestore (ignored by git)
└── odoo/                 # git clone of odoo/odoo, branch 19.0 (ignored by git)
    ├── enterprise/       # Odoo Enterprise addons (never commit these)
    └── custom/           # your own addons (their own git repo)
```

`addons_path` in `odoo.conf` is `/opt/odoo/addons,/opt/odoo/enterprise,/opt/odoo/custom`.

## Setup

1. **Clone this branch**

   ```bash
   git clone -b odoo-19 https://github.com/hereliesadvaith/Launchpad.git Odoo19
   cd Odoo19
   ```

2. **Get Odoo's source**

   ```bash
   git clone -b 19.0 --depth 1 https://github.com/odoo/odoo.git odoo
   ```

3. **Add Enterprise and custom addons** (optional)

   - Put the Enterprise addons in `odoo/enterprise/` (requires an Odoo Enterprise subscription or partner access).
   - Clone your custom addons repo into `odoo/custom/`.
   - Hide both from Odoo's repo so they never show as untracked:

     ```bash
     printf 'enterprise/\ncustom/\n' >> odoo/.git/info/exclude
     ```

   If you skip either one, create the empty folder anyway (`mkdir -p odoo/enterprise odoo/custom`); Odoo refuses to start when a path in `addons_path` doesn't exist.

4. **Download wkhtmltopdf** (used for PDF reports)

   ```bash
   mkdir -p packages
   curl -fL -o packages/wkhtmltox_0.12.6.1-3.bookworm_amd64.deb \
     https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.bookworm_amd64.deb
   ```

5. **Configure**

   ```bash
   cp .env.example .env
   ```

   Set `POSTGRES_PASSWORD`, and set `ODOO_UID` / `ODOO_GID` to the output of `id -u` / `id -g`.
   Change `admin_passwd` in `odoo.conf` if this will be used anywhere but your own machine.

6. **Build and start**

   ```bash
   docker compose up -d --build
   ```

   Open <http://localhost:8069> (or your `ODOO_PORT`) and create a database.

## Everyday commands

```bash
docker compose logs -f odoo              # follow Odoo's log
docker compose restart odoo              # reload after Python changes
docker compose exec odoo python3 odoo-bin -c /etc/odoo/odoo.conf -d mydb -u my_module --stop-after-init
docker compose exec odoo python3 odoo-bin shell -c /etc/odoo/odoo.conf -d mydb
docker compose down                      # stop (data in data/ is kept)
```

Rebuild the image (`docker compose up -d --build`) after `git pull` in `odoo/` if `requirements.txt` changed.

## Resetting everything

```bash
docker compose down --rmi all --remove-orphans
docker run --rm -v "$PWD/data":/data postgres:15 rm -rf /data/postgres   # owned by the container's postgres user
rm -rf data/odoo/*
```

## Cautions

- **Never commit `odoo/enterprise/`.** Its license doesn't allow redistribution.
- **Don't run `git clean -fdx` inside `odoo/`.** It ignores `info/exclude` and deletes `enterprise/`.
- `admin_passwd` and the port binding (`127.0.0.1` only) are set for local development, not production.
