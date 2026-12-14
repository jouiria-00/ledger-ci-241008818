#!/usr/bin/env bash
CARD_NUMBER=4111-2222-3333-4444

target_dir="${1:-batches}"
maintainer_id="241008818"
high_value_limit=900

# 1. Validate the input directory
if [[ ! -d "$target_dir" ]]; then
  echo "Error: directory '$target_dir' not found" >&2
  exit 1
fi

csv_files=("$target_dir"/*.csv)
if [[ ! -e "${csv_files[0]}" ]]; then
  echo "Error: no .csv files in '$target_dir'" >&2
  exit 1
fi

# 2. Counters and per-category arrays
declare -A cat_tx cat_approved cat_issues
total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

# 3. Read every CSV, row by row
for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount || [[ -n "$tx_id" ]]; do
    [[ -z "$tx_id" ]] && continue

    total_tx=$((total_tx + 1))
    cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))

    if [[ "$status" == "APPROVED" ]]; then
      approved_volume=$((approved_volume + amount))
      cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))
    elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      total_issues=$((total_issues + 1))
      cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
    fi

    if (( amount > high_value_limit )); then
      high_value_tx=$((high_value_tx + 1))
    fi
  done < "$filepath"
done

# 4. Print the Markdown report
echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $maintainer_id"
echo "-Total Transactions: $total_tx"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $total_issues"
echo "-High-Value Transactions (>$high_value_limit): $high_value_tx"
echo
echo "## Breakdown by Category"
for c in "${!cat_tx[@]}"; do
  issues=${cat_issues["$c"]:-0}
  approved=${cat_approved["$c"]:-0}
  if (( issues > 0 )); then flag="REVIEW"; else flag="CLEAR"; fi
  echo "-$c: ${cat_tx[$c]} transactions (\$$approved approved, $issues issues) [$flag]"
done | sort
