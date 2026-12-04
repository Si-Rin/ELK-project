# ======================================================================
# Projet pédagogique réalisé dans le cadre d'un TP de cybersécurité — environnement isolé, à des fins d'apprentissage uniquement.
# ======================================================================
FROM nginx:latest

RUN apt-get update \
    && apt-get install -y --no-install-recommends iproute2 \
    && rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]