#!/usr/bin/env bash
# Top 3 des vidéos du jour : vues gagnées depuis minuit (heure de Paris).
# Entrées : HOST, IG (id du compte), IG_TOKEN. Sortie : top.json (lu par count.json).
# last.json garde les vues de chaque vidéo au dernier passage ; base.json celles du début du jour.
set -e
day=$(TZ=Europe/Paris date +%F)
media=$(curl -s "https://${HOST}/v23.0/${IG}/media?fields=id,caption,media_type,permalink,timestamp&limit=30&access_token=${IG_TOKEN}")
echo "Médias : $(echo "$media" | jq -c '{videos: ([.data[]? | select(.media_type == "VIDEO")] | length), error: (.error | if . then {message, code} else null end)}')"
now='{}'
for id in $(echo "$media" | jq -r '.data[]? | select(.media_type == "VIDEO") | .id'); do
  v=$(curl -s "https://${HOST}/v23.0/${id}/insights?metric=views&access_token=${IG_TOKEN}" | jq '.data[0].values[0].value // .data[0].total_value.value // null')
  [ "$v" != "null" ] && now=$(echo "$now" | jq --arg id "$id" --argjson v "$v" '. + {($id): $v}')
done
# Nouveau jour : la base devient le dernier relevé de la veille.
if [ "$(jq -r '.day // ""' base.json 2>/dev/null)" != "$day" ]; then
  prev=$(jq '.views // {}' last.json 2>/dev/null || echo '{}')
  [ "$(jq -r '.day // ""' last.json 2>/dev/null)" = "$day" ] && prev='{}'
  jq -n --arg d "$day" --argjson v "$prev" '{day: $d, views: $v}' > base.json
fi
jq -n --arg d "$day" --argjson v "$now" '{day: $d, views: $v}' > last.json
# ready : false le premier jour (pas encore de relevé de la veille) : les vues du jour ne sont pas connues, on classe par vues totales.
echo "$media" | jq --argjson now "$now" --slurpfile base base.json '
  ($base[0].views | length > 0) as $ready |
  { ready: $ready, items: ([ .data[]? | select(.media_type == "VIDEO" and ($now[.id] != null)) |
    { title: ((.caption // "Sans légende") | split("\n")[0] | if length <= 44 then . else (.[0:45] | sub(" [^ ]*$"; "")) end), url: .permalink, posted: .timestamp,
      views: $now[.id], today: (if $ready then $now[.id] - ($base[0].views[.id] // 0) else null end) } ]
  | sort_by(-(.today // .views)) | .[0:3]) }' > top.json
echo "Top : $(jq -c '{ready, items: [.items[] | {today, views}]}' top.json)"
