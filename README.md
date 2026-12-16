# Odoo 19 — Docker dev stack

Local development stack for **Odoo 19** run from source, with Enterprise and custom addons, on **PostgreSQL 15**.

Unlike the official `odoo` image (which installs the packaged release), this image only provides the runtime: Odoo's source is a git checkout mounted into the container, so you can switch commits, patch core, and debug directly.

> **Development only.** Odoo runs single-process (no `workers`), the database manager is open, and the code is mounted live from the host. See [Not for production](#not-for-production).

## What's in the stack

| Service | Image | Notes |
|---|---|---|
| `db` | `postgres:15` | Healthchecked with `pg_isready`; Odoo waits until it is healthy |
| `odoo` | `odoo19:local` (built from `Dockerfile`) | Healthchecked on `/web/health`; runs under an init process |

The `odoo` image is Debian 12 with Python 3.11 (the versions Odoo 19's `requirements.txt` pins for Bookworm) and includes:

| Component | Why |
|---|---|
| Python venv from `odoo/requirements.txt` | Odoo's own pinned dependencies |
| `wkhtmltopdf` 0.12.6.1 (patched Qt) | PDF reports |
| `postgresql-client` 15 | `pg_dump` / `pg_restore` for database backup, duplicate and restore |
| `libmagic1` | File type detection for uploads (`python-magic`) |
| `rtlcss` (npm) | Stylesheets for right-to-left languages (Arabic, Hebrew, ...) |
| DejaVu and Noto CJK fonts | PDF reports in Latin and Chinese/Japanese/Korean scripts |

**Why Postgres 15:** Debian 12 ships `postgresql-client` 15, and `pg_dump` cannot dump a newer server. Keeping both on 15 keeps backup and duplicate working. Odoo 19 supports PostgreSQL 13 or later.

**File ownership:** the Odoo container runs as a non-root user with your host UID/GID, so files it writes to `data/odoo/` stay owned by you. `data/postgres/` is owned by the Postgres container's user.

**Ports:** Odoo is published on `127.0.0.1:${ODOO_PORT}` only. Postgres is not published at all; reach it through `docker compose exec db psql`.

## Layout

```
.
├── Dockerfile            # runtime image: system packages, rtlcss, Python venv
├── docker-compose.yml
├── odoo.conf             # mounted read-only at /etc/odoo/odoo.conf
├── .env.example          # copy to .env
├── packages/             # .deb files installed at build time (ignored by git)
├── data/                 # postgres data + Odoo filestore and sessions (ignored by git)
└── odoo/                 # git clone of odoo/odoo, branch 19.0 (ignored by git)
    ├── enterprise/       # Odoo Enterprise addons (never commit these)
    └── custom/           # your own addons (their own git repo)
```

`odoo.conf`:

```ini
[options]
admin_passwd = password
addons_path = /opt/odoo/addons,/opt/odoo/enterprise,/opt/odoo/custom
data_dir = /var/lib/odoo
http_interface = 0.0.0.0
http_port = 8069
```

Database connection settings come from `.env` through the `PGHOST`, `PGUSER` and `PGPASSWORD` environment variables, so they are not in `odoo.conf`.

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

3. **Add Enterprise and custom addons**

   - Put the Enterprise addons in `odoo/enterprise/` (requires an Odoo Enterprise subscription or partner access).
   - Clone your custom addons repo into `odoo/custom/`.
   - Hide both from Odoo's repo so they never show as untracked:

     ```bash
     printf 'enterprise/\ncustom/\n' >> odoo/.git/info/exclude
     ```

   If you don't have one of them, create the empty folder anyway (`mkdir -p odoo/enterprise odoo/custom`): Odoo refuses to start when a path in `addons_path` doesn't exist.

4. **Download wkhtmltopdf**

   ```bash
   mkdir -p packages
   curl -fL -o packages/wkhtmltox_0.12.6.1-3.bookworm_amd64.deb \
     https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.bookworm_amd64.deb
   ```

   The build fails if `packages/` has no `.deb`. This package is `amd64` only.

5. **Configure**

   ```bash
   cp .env.example .env
   ```

   | Variable | Meaning |
   |---|---|
   | `POSTGRES_USER`, `POSTGRES_PASSWORD` | Database role Odoo connects with |
   | `ODOO_PORT` | Host port for Odoo (bound to `127.0.0.1`) |
   | `ODOO_UID`, `ODOO_GID` | Your user and group ids: run `id -u` and `id -g` |

6. **Build and start**

   ```bash
   mkdir -p data/odoo         # create it as you; if Docker creates it, it is owned by root
   docker compose up -d --build
   docker compose ps          # db and odoo should both show (healthy)
   ```

   The first build takes a few minutes. Odoo's healthcheck allows 60 seconds for startup before it counts failures.

7. **Create a database**

   Open <http://localhost:8069> (or your `ODOO_PORT`). With no databases yet, Odoo shows the database manager; the master password is `admin_passwd` from `odoo.conf`.

## Everyday commands

```bash
docker compose logs -f odoo                 # follow Odoo's log
docker compose restart odoo                 # pick up Python changes
docker compose ps                           # status and health

# install or update a module
docker compose exec odoo python3 odoo-bin -c /etc/odoo/odoo.conf -d mydb -u my_module --stop-after-init

# Odoo shell
docker compose exec odoo python3 odoo-bin shell -c /etc/odoo/odoo.conf -d mydb

# psql
docker compose exec db psql -U odoo -d mydb   # use your POSTGRES_USER

docker compose down                         # stop; data/ is kept
```

## Updating Odoo

```bash
git -C odoo pull
docker compose up -d --build                # rebuilds only if requirements.txt changed
docker compose exec odoo python3 odoo-bin -c /etc/odoo/odoo.conf -d mydb -u all --stop-after-init
docker compose restart odoo
```

Do the same in `odoo/custom/` for your own addons (update just those modules with `-u`).

## Troubleshooting

- **`odoo` shows `(unhealthy)`:** see what the check returns:

  ```bash
  docker inspect --format '{{json .State.Health}}' $(docker compose ps -q odoo)
  ```

  An unhealthy container is only reported, not restarted.
- **`db` exits with an incompatible data directory error:** `data/postgres/` was created by a different Postgres major version. Back it up with that version, or reset (below).
- **Odoo exits with `addons_path` errors:** `odoo/enterprise/` or `odoo/custom/` is missing (see setup step 3).

## Resetting everything

Deletes all databases and the filestore.

```bash
docker compose down --rmi all --remove-orphans
docker run --rm -v "$PWD/data":/data postgres:15 rm -rf /data/postgres   # owned by the container's postgres user
rm -rf data/odoo/*
```

## Not for production

This stack is meant for a developer machine. Before running it in production you would need at least:

- `workers`, memory and time limits in `odoo.conf`, and port 8072 published for the websocket
- a reverse proxy with HTTPS, and `proxy_mode = True`
- `list_db = False`, a `dbfilter` and a strong `admin_passwd`
- scheduled backups of both the database and `data/odoo/filestore`
- a controlled update procedure (backup, stop, pull, `-u`, start) instead of pulling into a running instance

## Cautions

- **Never commit `odoo/enterprise/`.** Its license doesn't allow redistribution.
- **Don't run `git clean -fdx` inside `odoo/`.** It ignores `info/exclude` and deletes `enterprise/`.
