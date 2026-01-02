# Single container with all services for AWS ECS
# Alternative to docker-compose for single image deployment
FROM ubuntu:20.04

ENV DEBIAN_FRONTEND=noninteractive

# Install all required packages
RUN apt-get update && apt-get install -y \
    postgresql-13 \
    postgresql-contrib-13 \
    supervisor \
    curl \
    wget \
    gnupg \
    && rm -rf /var/lib/apt/lists/*

# Install Grafana
RUN wget -q -O - https://packages.grafana.com/gpg.key | apt-key add - && \
    echo "deb https://packages.grafana.com/oss/deb stable main" > /etc/apt/sources.list.d/grafana.list && \
    apt-get update && apt-get install -y grafana && \
    rm -rf /var/lib/apt/lists/*

# Install Adminer
RUN apt-get update && apt-get install -y \
    apache2 \
    php \
    php-pgsql \
    && rm -rf /var/lib/apt/lists/* && \
    wget -O /var/www/html/index.php https://www.adminer.org/latest.php

# Setup PostgreSQL
USER postgres
RUN /etc/init.d/postgresql start && \
    psql --command "CREATE USER authenta WITH PASSWORD 'Authenta@321';" && \
    createdb -O authenta authenta_model_monitoring

USER root

# Copy config files
COPY config/grafana_datasources.yaml /etc/grafana/provisioning/datasources/datasource.yaml
COPY dashboards/ /var/lib/grafana/dashboards/

# Create dashboard provisioning config
RUN mkdir -p /etc/grafana/provisioning/dashboards
RUN echo 'apiVersion: 1\nproviders:\n  - name: default\n    orgId: 1\n    folder: ""\n    type: file\n    disableDeletion: false\n    options:\n      path: /var/lib/grafana/dashboards' > /etc/grafana/provisioning/dashboards/dashboards.yaml

# Supervisor config
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf

# Expose ports
EXPOSE 3000 8080 5432

# Start supervisor
CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf"]