FROM debian:12

ARG ODOO_UID=1000
ARG ODOO_GID=1000
ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    PATH=/opt/venv/bin:$PATH

# System dependencies + local .deb packages from ./packages (e.g. wkhtmltopdf)
COPY packages/ /tmp/packages/
RUN apt-get update && apt-get install -y --no-install-recommends \
        python3 python3-venv python3-dev build-essential \
        libpq-dev libldap-dev libsasl2-dev libxml2-dev libxslt1-dev \
        libjpeg-dev zlib1g-dev libffi-dev libssl-dev libmagic1 \
        postgresql-client ca-certificates \
        fontconfig fonts-noto-cjk xfonts-75dpi xfonts-base libxrender1 libxext6 \
    && apt-get install -y --no-install-recommends /tmp/packages/*.deb \
    && rm -rf /var/lib/apt/lists/* /tmp/packages

# rtlcss: mirrors CSS for right-to-left languages (Arabic, Hebrew, ...)
RUN apt-get update && apt-get install -y --no-install-recommends npm \
    && npm install -g rtlcss \
    && npm cache clean --force \
    && rm -rf /var/lib/apt/lists/*

# Python dependencies
COPY odoo/requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/venv \
    && pip install --no-cache-dir -r /tmp/requirements.txt

# Non-root user matching the host UID/GID so ./data/odoo stays owned by you
RUN groupadd -g ${ODOO_GID} odoo \
    && useradd -m -u ${ODOO_UID} -g odoo odoo \
    && mkdir -p /var/lib/odoo && chown odoo:odoo /var/lib/odoo

USER odoo
WORKDIR /opt/odoo
EXPOSE 8069
CMD ["python3", "odoo-bin", "-c", "/etc/odoo/odoo.conf"]
