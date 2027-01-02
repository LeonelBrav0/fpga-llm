#!/usr/bin/env bash
if ! command -v git >/dev/null 2>&1; then
   echo "find-revision.sh: git not found -- firmware will report GIT_VERSION=unknown" >&2
   rev="unknown"
   dirty=""
elif rev="$(git rev-parse --short=7 HEAD 2>/dev/null)"; then
   if output=$(git status --porcelain -- .) && [[ -z "$output" ]]; then
     # Working directory clean
     dirty=" "
   else
     # Uncommitted changes
     dirty="+"
   fi
else
   echo "find-revision.sh: not a git checkout -- firmware will report GIT_VERSION=unknown" >&2
   rev="unknown"
   dirty=""
fi

ts="$(date +%s)"


cat <<EOF
package revision;

localparam bit [63:0] GIT_VERSION = { "${rev}${dirty}" };
localparam bit [31:0] BUILD_TIME = 32'd${ts};

endpackage : revision
EOF
