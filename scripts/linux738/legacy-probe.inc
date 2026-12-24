 elif [ -n "$broken" ] && [ "$(digest "$home/legacy-fixes.sh")" = '@LEGACY_HASH@' ] &&
      sh "$home/legacy-fixes.sh" probe >legacy.snapshot; then
   kind=legacy
