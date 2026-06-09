#!/usr/bin/env bash
# Rebuild the charon fork after editing it.
# Produces repos/charon/bin/{charon,charon-driver}.
#
# NOTE: after a charon change that affects the LLBC format, you MUST also
# rebuild aeneas (scripts/build-aeneas.sh) so its deserializer matches.
set -euo pipefail
P3_EXTRACT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MAKE="${MAKE:-gmake}"
cd "$P3_EXTRACT_DIR/repos/charon"
"$MAKE" build-charon-rust
echo "charon rebuilt: $("$P3_EXTRACT_DIR/repos/charon/bin/charon" version 2>/dev/null || echo '??')"
