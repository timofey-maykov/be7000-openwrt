#!/bin/sh
set -eu
[ "$(beam-fixes broken)" = be7000-mlo-fix ]
[ ! -d /tmp/be7000-5g-split.running ]
beam-fixes install be7000-mlo-fix 1.6.8-r3
[ -z "$(beam-fixes broken)" ]
[ "$(beam-fixes mlo-status)" = ready ]
