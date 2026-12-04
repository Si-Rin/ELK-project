#!/bin/bash
# ======================================================================
# Projet pédagogique réalisé dans le cadre d'un TP de cybersécurité — environnement isolé, à des fins d'apprentissage uniquement.
# ======================================================================
# watch_and_block.sh — surveillance simple + blocage automatique

LOGFILE="/var/log/nginx/access.log"
THRESHOLD=10          # nb de requêtes max
WINDOW=10             # en secondes (seuil pour déclencher le blocage)
BLOCKED_FILE="/tmp/blocked_ips.txt"

touch "$BLOCKED_FILE"
echo "[*] Surveillance démarrée sur $LOGFILE (seuil: $THRESHOLD req / ${WINDOW}s)"

tail -F "$LOGFILE" | while read -r line; do
    IP=$(echo "$line" | grep -oP '"remote_addr":"\K[0-9.]+')
    [ -z "$IP" ] && continue

    NOW=$(date +%s)
    echo "$NOW $IP" >> /tmp/req_log.txt

    # Compter les requêtes de cette IP dans la fenêtre glissante
    COUNT=$(awk -v ip="$IP" -v now="$NOW" -v win="$WINDOW" \
        '$2==ip && (now-$1)<=win {c++} END{print c+0}' /tmp/req_log.txt)

    if [ "$COUNT" -ge "$THRESHOLD" ] && ! grep -qxF "$IP" "$BLOCKED_FILE"; then
        echo "[!] $(date) — IP suspecte détectée: $IP ($COUNT requêtes en ${WINDOW}s)"
        iptables -I FORWARD -s "$IP" -j DROP
        echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) BLOCKED-IP: SRC=$IP ACTION=DROP REASON=rate-limit-exceeded COUNT=$COUNT" >> /var/log/firewall/firewall.log
        echo "$IP" >> "$BLOCKED_FILE"
        echo "[+] $IP bloquée automatiquement."
    fi
done