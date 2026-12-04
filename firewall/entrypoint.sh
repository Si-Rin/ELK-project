#!/bin/bash
# ======================================================================
# Projet pédagogique réalisé dans le cadre d'un TP de cybersécurité — environnement isolé, à des fins d'apprentissage uniquement.
# ======================================================================
set -e

echo "[*] Création du répertoire de logs..."
mkdir -p /var/log/firewall
touch /var/log/firewall/firewall.log

echo "[*] Démarrage de rsyslog..."
rsyslogd

echo "[*] Initialisation des règles iptables de base..."

# 2. Politique par défaut : on bloque tout, on autorise explicitement
iptables -P FORWARD DROP
iptables -P INPUT ACCEPT
iptables -P OUTPUT ACCEPT

# 3. Autoriser les connexions déjà établies (retour de trafic)
iptables -A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT

# 4. Autoriser le trafic HTTP de l'attaquant vers le web_server (port 80 uniquement)
iptables -A FORWARD -s 172.21.0.0/24 -d 172.20.0.10 -p tcp --dport 80 -j ACCEPT

# 5. Autoriser le scan/exploit vers metasploitable
iptables -A FORWARD -s 172.21.0.0/24 -d 172.20.0.11 -j ACCEPT

# 6. Logger tout ce qui est rejeté (utile pour Kibana : traçabilité des tentatives bloquées)
iptables -A FORWARD -j LOG --log-prefix "FW-DROP: " --log-level 4

# 7. Garder le conteneur actif
echo "[firewall_node] Règles iptables appliquées :"
iptables -L -v -n

echo "[*] Démarrage de la surveillance automatique..."
exec /watch_and_block.sh