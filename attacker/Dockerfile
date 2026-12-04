# ======================================================================
# Projet pédagogique réalisé dans le cadre d'un TP de cybersécurité — environnement isolé, à des fins d'apprentissage uniquement.
# ======================================================================
FROM kalilinux/kali-rolling

# Installer outils nécessaires (minimaux pour TP)
RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      hping3 nmap metasploit-framework curl wget netcat-openbsd iputils-ping vim iproute2 && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

# Créer un répertoire pour sauvegarder les résultats
RUN mkdir -p /data && chmod 755 /data

# Copier l'entrypoint qui configure le réseau
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]

# Démarrer un shell interactif, laisser le conteneur démarré
CMD ["/bin/bash"]
