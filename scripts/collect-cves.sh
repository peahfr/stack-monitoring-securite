#!/bin/bash
#===============================================================================
# Script de collecte des CVEs via Vulnx/cvemap
# 
# Ce script collecte les CVEs pour les vendors configurés et génère des fichiers
# JSON exploitables par Grafana/Loki.
#
# Usage: ./collect-cves.sh
# Cron recommandé: 0 */6 * * * /opt/vulnx/collect-cves.sh
#===============================================================================

set -euo pipefail

#-------------------------------------------------------------------------------
# CONFIGURATION - ⚠️ À MODIFIER SELON VOTRE ENVIRONNEMENT
#-------------------------------------------------------------------------------

# Vendors à surveiller (adapter à votre infrastructure)
VENDORS=(
    "fortinet"
    "ubuntu"
    "debian"
    "microsoft"
    "cisco"
    # Ajouter vos vendors ici
)

# Répertoire de sortie
OUTPUT_DIR="/opt/vulnx/data"

# Sévérités à collecter
SEVERITIES="critical,high"

# Inclure uniquement les CVEs avec KEV (true/false)
KEV_ONLY="false"

# Inclure uniquement les CVEs avec PoC (true/false)
POC_ONLY="false"

# Logs
LOG_FILE="/var/log/vulnx-collect.log"

#-------------------------------------------------------------------------------
# FONCTIONS
#-------------------------------------------------------------------------------

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

collect_vendor() {
    local vendor=$1
    local output_file="$OUTPUT_DIR/${vendor}-cves.json"
    local cmd="cvemap -vendor $vendor -severity $SEVERITIES -json"
    
    # Ajouter les filtres optionnels
    [[ "$KEV_ONLY" == "true" ]] && cmd="$cmd -kev true"
    [[ "$POC_ONLY" == "true" ]] && cmd="$cmd -poc true"
    
    log "Collecte des CVEs pour: $vendor"
    
    if $cmd -o "$output_file" 2>/dev/null; then
        local count=$(jq 'length' "$output_file" 2>/dev/null || echo "0")
        log "  → $count CVEs collectées pour $vendor"
    else
        log "  → Erreur lors de la collecte pour $vendor"
        echo "[]" > "$output_file"
    fi
}

merge_results() {
    log "Fusion des résultats..."
    
    local all_files=()
    for vendor in "${VENDORS[@]}"; do
        local file="$OUTPUT_DIR/${vendor}-cves.json"
        [[ -f "$file" ]] && all_files+=("$file")
    done
    
    if [ ${#all_files[@]} -gt 0 ]; then
        jq -s 'add | unique_by(.cve_id)' "${all_files[@]}" > "$OUTPUT_DIR/all-cves.json"
        local total=$(jq 'length' "$OUTPUT_DIR/all-cves.json")
        log "Total: $total CVEs uniques"
    else
        echo "[]" > "$OUTPUT_DIR/all-cves.json"
        log "Aucun résultat à fusionner"
    fi
}

generate_stats() {
    log "Génération des statistiques..."
    
    local all_file="$OUTPUT_DIR/all-cves.json"
    
    if [[ -f "$all_file" ]]; then
        jq '{
            total: length,
            critical: [.[] | select(.severity == "CRITICAL")] | length,
            high: [.[] | select(.severity == "HIGH")] | length,
            medium: [.[] | select(.severity == "MEDIUM")] | length,
            low: [.[] | select(.severity == "LOW")] | length,
            with_kev: [.[] | select(.kev != null)] | length,
            with_poc: [.[] | select(.poc != null and .poc != false)] | length,
            last_update: now | strftime("%Y-%m-%dT%H:%M:%SZ")
        }' "$all_file" > "$OUTPUT_DIR/stats.json"
        
        log "Statistiques générées dans stats.json"
    fi
}

#-------------------------------------------------------------------------------
# MAIN
#-------------------------------------------------------------------------------

main() {
    log "=== Début de la collecte CVE ==="
    
    # Créer le répertoire si nécessaire
    mkdir -p "$OUTPUT_DIR"
    
    # Collecter pour chaque vendor
    for vendor in "${VENDORS[@]}"; do
        collect_vendor "$vendor"
        sleep 2  # Éviter le rate limiting
    done
    
    # Fusionner les résultats
    merge_results
    
    # Générer les stats
    generate_stats
    
    log "=== Collecte terminée ==="
}

main "$@"
