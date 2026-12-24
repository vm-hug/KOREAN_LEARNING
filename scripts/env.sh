#!/usr/bin/env bash

# Read literal dotenv values. Never evaluate lines as shell code.
load_project_env() {
  if [ ! -f "$1" ]; then
    echo "Chạy cp .env.example .env trước khi khởi động." >&2
    return 1
  fi

  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    case "$line" in
      ''|'#'*) continue ;;
    esac
    if [[ ! "$line" =~ ^[A-Z_][A-Z0-9_]*= ]]; then
      echo "Định dạng .env không hợp lệ. Dùng mỗi dòng một KEY=value." >&2
      return 1
    fi
    local key=${line%%=*}
    # Existing caller overrides take precedence.
    if [ -z "${!key+x}" ] && [ -n "${line#*=}" ]; then
      export "$line"
    fi
  done < "$1"
}
