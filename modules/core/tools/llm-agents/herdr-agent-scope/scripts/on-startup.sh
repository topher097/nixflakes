#!/usr/bin/env bash
# startup hook: tag panes first, then scope the panel to the focused workspace's
# repo. Sequential because herdr starts startup hooks asynchronously.
set -euo pipefail

dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

bash "$dir/tag-all-panes.sh"
exec bash "$dir/apply-scope.sh"
