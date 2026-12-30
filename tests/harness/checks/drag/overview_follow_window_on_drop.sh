#!/usr/bin/env bash
# harness: outputs=1
# Following a drop should depend on the setting for both existing and newly inserted workspaces.
set -euo pipefail
source "$UMBRIEL_HARNESS_LIB"

cat >> "$UMBRIEL_CONFIG" <<'CONFIG'
[animation]
enabled = false
[output."HEADLESS-1"]
workspaces = "dynamic"
[overview]
zoom = 0.5
CONFIG
"$UMBRIEL" msg config-reload > /dev/null

spawn_card() {
  foot --title="$1" sh -c 'sleep 120' > /dev/null 2>&1 &
  await_window "$1"
  "$UMBRIEL" settle
}

workspace_id() {
  "$UMBRIEL" workspaces --json | jq -er ".[] | select(.index == $1) | .id"
}

spawn_card anchor
source_id=$(workspace_id 1)
for kind in floating tiled; do
  for target in existing gap; do
    for follow in true false; do
      title="$kind-$target-$follow"
      "$UMBRIEL" config set overview.follow_window_on_drop "$follow"
      spawn_card "$title"
      if [[ $kind == floating ]]; then
        "$UMBRIEL" msg window-toggle-floating > /dev/null
        "$UMBRIEL" settle
      fi
      before=$(workspace_id 2)
      # At half zoom the first preview spans y=180..540 and the next starts at 576.
      read -r x y < <(window_by_title "$title" | jq -r '"\(320 + (.x + .w / 2) / 2 | floor) \(180 + (.y + .h / 2) / 2 | floor)"')
      drop_y=640
      if [[ $target == gap ]]; then
        drop_y=558
      fi
      "$UMBRIEL" msg overview-open > /dev/null
      "$UMBRIEL" settle
      "$UMBRIEL_POINTER_CLIENT" 1280 720 move "$x" "$y" press 272 move "$x" 470 move 640 "$drop_y" release 272
      "$UMBRIEL" settle

      destination=$(workspace_id 2)
      expected=$source_id
      focused=anchor
      if [[ $follow == true ]]; then
        expected=$destination
        focused=$title
      fi
      active=$("$UMBRIEL" workspaces --json | jq -er '.[] | select(.active) | .id')
      if [[ $target == gap && $before == "$destination" || $target == existing && $before != "$destination" ||
        $(window_by_title "$title" | jq -r '.workspace') != "$destination" || $active != "$expected" ]] ||
        ! window_by_title "$focused" | jq -e '.focused' > /dev/null; then
        echo "$title: expected destination $destination, active $expected, focus $focused"
        "$UMBRIEL" workspaces --json
        "$UMBRIEL" windows --json
        exit 1
      fi
      "$UMBRIEL" msg overview-close > /dev/null
      "$UMBRIEL" settle
      "$UMBRIEL" msg workspace-switch --index 1 > /dev/null
      "$UMBRIEL" settle
    done
  done
done
