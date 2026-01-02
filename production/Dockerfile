From ubuntu:20.04

ENV DEBIAN_FRONTEND=noninteractive

# -------------------------
# Install system packages
# -------------------------

RUN apt-get update && apt-get install -y \
    postgresql-client-12 \
    supervisor \
    apache2 \
    php \
    php-pgsql \
    curl \
    wget \
    gnupg \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# -------------------------
# Install Grafana OSS
# -------------------------

RUN wget -q -O - https://packages.grafana.com/gpg.key | apt-key add - && \
    echo "deb https://packages.grafana.com/oss/deb stable main" > /etc/apt/sources.list.d/grafana.list && \
    apt-get update && apt-get install -y grafana && \
    rm -rf /var/lib/apt/lists/*

# -------------------------
# Install Adminer
# -------------------------

RUN wget -O /var/www/html/index.php https://www.adminer.org/latest.php

# -------------------------
# Create EFS directories
# -------------------------

RUN mkdir -p \
    /efs/postgres \
    /efs/grafana \
    /efs/dashboards \
    /efs/logs && \
    chown -R 999:999 /efs/postgres && \
    chown -R grafana:grafana /efs/grafana && \
    chown -R grafana:grafana /efs/dashboards && \
    chown -R www-data:www-data /efs/logs

# -------------------------
# Grafana provisioning
# -------------------------

COPY config/grafana_datasources.yaml /etc/grafana/provisioning/datasources/datasource.yaml

COPY config/grafana_dashboards.yaml /etc/grafana/provisioning/dashboards/dashboards.yaml

COPY dashboards/ /efs/dashboards/

# -------------------------
# Supervisor config
# -------------------------

COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf

EXPOSE 3000 8080

CMD ["/usr/bin/supervisord", "-n"]
