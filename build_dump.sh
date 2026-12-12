#!/bin/sh
# собирает дамп из schema + seed
DB="a.chesnokov"
{
  echo "drop database if exists \"$DB\" with (force);"
  echo "create database \"$DB\" encoding 'UTF8' template template0;"
  printf '%s\n' "\\connect \"$DB\""
  cat db/schema.sql db/seed.sql
} > "$DB.sql"
