# ======================================================================
# Projet pédagogique réalisé dans le cadre d'un TP de cybersécurité — environnement isolé, à des fins d'apprentissage uniquement.
# ======================================================================
FROM ubuntu:latest

# Installer iptables, SSH, et les outils nécessaires au script de surveillance
RUN apt-get update && apt-get install -y iptables curl gawk rsyslog

# Copier le script de surveillance
COPY watch_and_block.sh /watch_and_block.sh
RUN chmod +x /watch_and_block.sh

# Copier l'entrypoint qui démarre tout
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Copier la configuration rsyslog pour logger les paquets rejetés par iptables
COPY conf/rsyslog-iptables.conf /etc/rsyslog.d/10-iptables.conf

ENTRYPOINT ["/entrypoint.sh"]