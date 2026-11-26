#!/usr/bin/env bash
# Refresh the OmniRoute model list in opencode.json from a running gateway.
#
# Usage: modules/core/tools/llm-agents/update_omniroute_models.sh
# Rebuild the machine afterwards to roll the new model list out.
#
# Environment:
#   OMNIROUTE_BASE_URL  gateway root (default http://localhost:20128)
#   OMO_PREFIXES        comma separated id prefixes to keep
#                       (default auto,ddgw,cfp,unc: routers plus the
#                       keyless providers; add e.g. opencode-go once that
#                       provider is connected in the OmniRoute dashboard)
set -euo pipefail

config_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
config="$config_dir/opencode.json"
base_url="${OMNIROUTE_BASE_URL:-http://localhost:20128}"
prefixes="${OMO_PREFIXES:-auto,ddgw,cfp,unc}"

command -v jq >/dev/null || {
  echo "missing required tool: jq" >&2
  exit 1
}

trap 'rm -f "$config.tmp"' EXIT

catalog="$(curl -fsS --max-time 60 "$base_url/v1/models")"

models="$(jq --arg keep "$prefixes" '
  def kept:
    (.id | startswith("auto/"))
    or ((.id | split("/")[0]) as $p | ($keep | split(",") | index($p)) != null);
  .data
  | map(select(kept))
  | map({
      key: .id,
      value: {
        name: .id,
        attachment: ((.input_modalities // []) | index("image")) != null,
        reasoning: (.capabilities.reasoning // false),
        temperature: (.capabilities.temperature // false),
        tool_call: (.capabilities.tool_calling // false),
        limit: {
          context: (.context_length // 0),
          input: (.max_input_tokens // 0),
          output: (.max_output_tokens // 0)
        }
      }
    })
  | from_entries
' <<<"$catalog")"

count="$(jq 'length' <<<"$models")"
if ((count == 0)); then
  echo "no models matched prefixes '$prefixes' at $base_url" >&2
  exit 1
fi

jq --argjson models "$models" '
  .provider.omniroute.models = $models
' "$config" >"$config.tmp"

mv "$config.tmp" "$config"
echo "updated $config with $count OmniRoute models"
