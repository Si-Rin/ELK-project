#!/bin/bash
# ======================================================================
# Projet pédagogique réalisé dans le cadre d'un TP de cybersécurité — environnement isolé, à des fins d'apprentissage uniquement.
# ======================================================================
set -e

echo "[*] Configuration de la route vers dmz via le firewall..."
ip route add 172.20.0.0/24 via 172.21.0.2 2>/dev/null || true
echo "[*] Table de routage actuelle :"
ip route

exec "$@"