{
  config,
  nixpkgs-unstable,
  pkgs,
  lib,
  ...
}:

let
  unstablePkgs = nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  mediaRoot = "/mnt/storage/nas/Media";
  downloadsRoot = "${mediaRoot}/Downloads";
  filmRoot = "${mediaRoot}/Film";
  seriesRoot = "${mediaRoot}/Series";
in
{
  services.jellyfin = {
    enable = true;
    openFirewall = true;
  };
  services.seerr = {
    enable = true;
    openFirewall = true;
  };
  services.sonarr = {
    enable = true;
    openFirewall = true;
    group = "media";
  };
  services.radarr = {
    enable = true;
    openFirewall = true;
    group = "media";
  };
  services.prowlarr = {
    enable = true;
    openFirewall = true;
  };

  systemd.services.jellyfin-kodi-sync-queue = {
    description = "Installeer Jellyfin Kodi Sync Queue plugin";

    before = [ "jellyfin.service" ];
    wantedBy = [ "jellyfin.service" ];

    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];

    serviceConfig = {
      Type = "oneshot";
      # User = "jellyfin";
      # Group = "jellyfin";
      RemainAfterExit = true;
    };

    script =
      let
        kodiSyncPlugin = pkgs.fetchzip {
          url = "https://github.com/jellyfin/jellyfin-plugin-kodisyncqueue/releases/download/v15/kodi-sync-queue_15.0.0.0.zip";
          stripRoot = false;
          sha256 = "sha256-xtlG3UQ/WClt/Hvxe+oId2CeJ+PWMDXBUJXh5+k+mZQ=";
        };
      in
      ''
        PLUGIN_DIR="/var/lib/jellyfin/plugins/KodiSyncQueue"

        rm -rf "$PLUGIN_DIR"
        mkdir -p "$PLUGIN_DIR"

        cp -r "${kodiSyncPlugin}" "$PLUGIN_DIR"

        chown -R jellyfin:jellyfin "$PLUGIN_DIR"
        chmod -R 755 "$PLUGIN_DIR"
      '';
  };

  # Restrict Prowlarr to IPv4 to prevent SSL certificate name mismatches.
  # RemoteCertificateNameMismatch + RemoteCertificateChainErrors is caused by
  # IPv6 routing to CDN endpoints that serve a certificate for a different domain.
  systemd.services.prowlarr.serviceConfig.RestrictAddressFamilies = [
    "AF_INET"
    "AF_UNIX"
  ];
  services.flaresolverr = {
    enable = true;
    openFirewall = true;
  };

  services.transmission = {
    enable = true;
    openFirewall = true;
    group = "media";
    settings = {
      "download-dir" = "${downloadsRoot}/completed";
      "incomplete-dir" = "${downloadsRoot}/incomplete";
      "incomplete-dir-enabled" = true;
      "umask" = 2;
      "rpc-bind-address" = "0.0.0.0";
      "rpc-whitelist-enabled" = false;
    };
  };

  users.groups.media.gid = 993;
  users.users.jellyfin.extraGroups = [ "media" ];
  users.users.sonarr.extraGroups = [
    "transmission"
    "media"
  ];
  users.users.radarr.extraGroups = [
    "transmission"
    "media"
  ];
  users.users.transmission.extraGroups = [ "media" ];

  systemd.services.sonarr.serviceConfig.UMask = lib.mkForce "002";
  systemd.services.radarr.serviceConfig.UMask = lib.mkForce "002";
  systemd.services.jellyfin.serviceConfig.UMask = lib.mkForce "002";
  systemd.services.transmission.serviceConfig.UMask = lib.mkForce "002";

  # Auto-wire Transmission + root folders into Radarr/Sonarr,
  # connect both to Prowlarr, and create Ultra-HD quality profiles.
  systemd.services.arr-bootstrap = {
    description = "Bootstrap ARR stack connections and 4K quality profiles";
    after = [
      "radarr.service"
      "sonarr.service"
      "prowlarr.service"
      "flaresolverr.service"
      "transmission.service"
    ];
    wants = [
      "radarr.service"
      "sonarr.service"
      "prowlarr.service"
      "flaresolverr.service"
      "transmission.service"
    ];
    wantedBy = [ "multi-user.target" ];
    path = with pkgs; [
      curl
      jq
      gnugrep
      coreutils
      bash
    ];
    serviceConfig.Type = "oneshot";
    script = ''
      set -euo pipefail

      wait_for() {
        local url=$1 name=$2 n=0
        echo "Waiting for $name..."
        while ! curl -s -o /dev/null --max-time 5 "$url" 2>/dev/null; do
          n=$((n+1)); [ $n -ge 36 ] && { echo "$name not ready, skipping"; exit 0; }
          sleep 5
        done
        echo "$name ready"
      }

      get_key() { grep -oP '(?<=<ApiKey>)[^<]+' "$1" 2>/dev/null || true; }

      wait_for "http://localhost:7878/api/v3/system/status" "Radarr"
      wait_for "http://localhost:8989/api/v3/system/status" "Sonarr"
      wait_for "http://localhost:9696/api/v1/system/status" "Prowlarr"
      wait_for "http://localhost:8191/" "FlareSolverr"

      radarr_key=$(get_key /var/lib/radarr/.config/Radarr/config.xml)
      sonarr_key=$(get_key /var/lib/sonarr/.config/NzbDrone/config.xml)
      prowlarr_key=$(get_key /var/lib/prowlarr/config.xml)

      [ -z "$radarr_key" ]   && { echo "Radarr key missing";   exit 0; }
      [ -z "$sonarr_key" ]   && { echo "Sonarr key missing";   exit 0; }
      [ -z "$prowlarr_key" ] && { echo "Prowlarr key missing"; exit 0; }

      prowlarr_indexer_count=$(curl -s -H "X-Api-Key: $prowlarr_key" \
        http://localhost:9696/api/v1/indexer | jq 'length')
      if [ "$prowlarr_indexer_count" -eq 0 ]; then
        echo "Prowlarr has 0 indexers configured; add at least one indexer in Prowlarr first"
        exit 0
      fi

      # Ensure media directories exist (ZFS may not have been mounted when tmpfiles ran)
      mkdir -p "${filmRoot}" "${seriesRoot}" "${downloadsRoot}/completed" "${downloadsRoot}/incomplete"
      mkdir -p "${downloadsRoot}/completed/radarr" "${downloadsRoot}/completed/sonarr"
      # Set group ownership and setgid so new files inherit the media group.
      # On NFS mounts that squash ownership the chown may silently no-op.
      chown :media "${filmRoot}" "${seriesRoot}" \
        "${downloadsRoot}" "${downloadsRoot}/completed" "${downloadsRoot}/incomplete" \
        "${downloadsRoot}/completed/radarr" "${downloadsRoot}/completed/sonarr" 2>/dev/null || true
      chmod 2775 "${filmRoot}" "${seriesRoot}" \
        "${downloadsRoot}" "${downloadsRoot}/completed" "${downloadsRoot}/incomplete" \
        "${downloadsRoot}/completed/radarr" "${downloadsRoot}/completed/sonarr" || true

      #
      # ── Radarr ──────────────────────────────────────────────────────
      #

      # Transmission download client
      if ! curl -sf -H "X-Api-Key: $radarr_key" http://localhost:7878/api/v3/downloadclient \
          | jq -e '[.[].name] | contains(["Transmission"])' > /dev/null; then
        echo "Radarr: adding Transmission"
        jq -n '{
          name:"Transmission",enable:true,protocol:"torrent",priority:1,
          removeCompletedDownloads:true,removeFailedDownloads:true,
          fields:[
            {name:"host",value:"localhost"},{name:"port",value:9091},
            {name:"useSsl",value:false},{name:"urlBase",value:"/transmission/"},
            {name:"movieCategory",value:"radarr"},{name:"movieImportedCategory",value:""},
            {name:"recentMoviePriority",value:0},{name:"olderMoviePriority",value:0},
            {name:"addPaused",value:false}
          ],
          implementationName:"Transmission",implementation:"Transmission",
          configContract:"TransmissionSettings",tags:[]
        }' | curl -s -X POST -H "X-Api-Key: $radarr_key" \
            -H "Content-Type: application/json" -d @- \
            http://localhost:7878/api/v3/downloadclient
      fi

      # Root folder
      if ! curl -sf -H "X-Api-Key: $radarr_key" http://localhost:7878/api/v3/rootfolder \
          | jq -e --arg p "${filmRoot}" 'map(.path | rtrimstr("/")) | index($p) != null' > /dev/null; then
        echo "Radarr: adding root folder ${filmRoot}"
        jq -n --arg p "${filmRoot}/" '{path:$p}' \
          | curl -s -X POST -H "X-Api-Key: $radarr_key" \
              -H "Content-Type: application/json" -d @- \
              http://localhost:7878/api/v3/rootfolder

        if ! curl -sf -H "X-Api-Key: $radarr_key" http://localhost:7878/api/v3/rootfolder \
            | jq -e --arg p "${filmRoot}" 'map(.path | rtrimstr("/")) | index($p) != null' > /dev/null; then
          echo "Radarr: root folder still missing after add attempt"
        fi
      fi

      # Ultra-HD quality profile
      if ! curl -sf -H "X-Api-Key: $radarr_key" http://localhost:7878/api/v3/qualityprofile \
          | jq -e '[.[].name] | contains(["Ultra-HD"])' > /dev/null; then
        echo "Radarr: creating Ultra-HD profile"
        defs=$(curl -sf -H "X-Api-Key: $radarr_key" http://localhost:7878/api/v3/qualitydefinition)
        items=$(echo "$defs" | jq '[.[] | {quality:.quality,allowed:(.quality.name | test("2160|4K|UHD|Remux";"i")),items:[]}]')
        cutoff=$(echo "$defs" | jq 'map(select(.quality.name | test("2160|Remux";"i"))) | .[0].quality.id // 20')
        jq -n --argjson items "$items" --argjson cutoff "$cutoff" '{
          name:"Ultra-HD",upgradeAllowed:true,cutoff:$cutoff,
          items:$items,minFormatScore:0,cutoffFormatScore:0,
          formatItems:[],language:{id:1,name:"English"}
        }' | curl -s -X POST -H "X-Api-Key: $radarr_key" \
            -H "Content-Type: application/json" -d @- \
            http://localhost:7878/api/v3/qualityprofile
      fi

      # Media management: hardlinks + auto-unmonitor deleted movies
      radarr_mm=$(curl -sf -H "X-Api-Key: $radarr_key" http://localhost:7878/api/v3/config/mediamanagement)
      if echo "$radarr_mm" | jq -e '.copyUsingHardlinks == false or .autoUnmonitorPreviouslyDownloadedMovies == false' > /dev/null; then
        echo "Radarr: enabling hardlinks and auto-unmonitor"
        echo "$radarr_mm" | jq '.copyUsingHardlinks = true | .autoUnmonitorPreviouslyDownloadedMovies = true' \
          | curl -s -X PUT -H "X-Api-Key: $radarr_key" \
              -H "Content-Type: application/json" -d @- \
              http://localhost:7878/api/v3/config/mediamanagement
      fi

      #
      # ── Sonarr ──────────────────────────────────────────────────────
      #

      if ! curl -sf -H "X-Api-Key: $sonarr_key" http://localhost:8989/api/v3/downloadclient \
          | jq -e '[.[].name] | contains(["Transmission"])' > /dev/null; then
        echo "Sonarr: adding Transmission"
        jq -n '{
          name:"Transmission",enable:true,protocol:"torrent",priority:1,
          removeCompletedDownloads:true,removeFailedDownloads:true,
          fields:[
            {name:"host",value:"localhost"},{name:"port",value:9091},
            {name:"useSsl",value:false},{name:"urlBase",value:"/transmission/"},
            {name:"tvCategory",value:"sonarr"},{name:"tvImportedCategory",value:""},
            {name:"recentTvPriority",value:0},{name:"olderTvPriority",value:0},
            {name:"addPaused",value:false}
          ],
          implementationName:"Transmission",implementation:"Transmission",
          configContract:"TransmissionSettings",tags:[]
        }' | curl -s -X POST -H "X-Api-Key: $sonarr_key" \
            -H "Content-Type: application/json" -d @- \
            http://localhost:8989/api/v3/downloadclient
      fi

      if ! curl -sf -H "X-Api-Key: $sonarr_key" http://localhost:8989/api/v3/rootfolder \
          | jq -e --arg p "${seriesRoot}" 'map(.path | rtrimstr("/")) | index($p) != null' > /dev/null; then
        echo "Sonarr: adding root folder ${seriesRoot}"
        jq -n --arg p "${seriesRoot}/" '{path:$p}' \
          | curl -s -X POST -H "X-Api-Key: $sonarr_key" \
              -H "Content-Type: application/json" -d @- \
              http://localhost:8989/api/v3/rootfolder

        if ! curl -sf -H "X-Api-Key: $sonarr_key" http://localhost:8989/api/v3/rootfolder \
            | jq -e --arg p "${seriesRoot}" 'map(.path | rtrimstr("/")) | index($p) != null' > /dev/null; then
          echo "Sonarr: root folder still missing after add attempt"
        fi
      fi

      if ! curl -sf -H "X-Api-Key: $sonarr_key" http://localhost:8989/api/v3/qualityprofile \
          | jq -e '[.[].name] | contains(["Ultra-HD"])' > /dev/null; then
        echo "Sonarr: creating Ultra-HD profile"
        defs=$(curl -sf -H "X-Api-Key: $sonarr_key" http://localhost:8989/api/v3/qualitydefinition)
        items=$(echo "$defs" | jq '[.[] | {quality:.quality,allowed:(.quality.name | test("2160|4K|UHD|Remux";"i")),items:[]}]')
        cutoff=$(echo "$defs" | jq 'map(select(.quality.name | test("2160|Remux";"i"))) | .[0].quality.id // 20')
        jq -n --argjson items "$items" --argjson cutoff "$cutoff" '{
          name:"Ultra-HD",upgradeAllowed:true,cutoff:$cutoff,
          items:$items,minFormatScore:0,cutoffFormatScore:0,
          formatItems:[],language:{id:1,name:"English"}
        }' | curl -s -X POST -H "X-Api-Key: $sonarr_key" \
            -H "Content-Type: application/json" -d @- \
            http://localhost:8989/api/v3/qualityprofile
      fi

      # Media management: hardlinks + auto-unmonitor deleted episodes
      sonarr_mm=$(curl -sf -H "X-Api-Key: $sonarr_key" http://localhost:8989/api/v3/config/mediamanagement)
      if echo "$sonarr_mm" | jq -e '.copyUsingHardlinks == false or .autoUnmonitorPreviouslyDownloadedEpisodes == false' > /dev/null; then
        echo "Sonarr: enabling hardlinks and auto-unmonitor"
        echo "$sonarr_mm" | jq '.copyUsingHardlinks = true | .autoUnmonitorPreviouslyDownloadedEpisodes = true | .deleteEmptyFolders = true' \
          | curl -s -X PUT -H "X-Api-Key: $sonarr_key" \
              -H "Content-Type: application/json" -d @- \
              http://localhost:8989/api/v3/config/mediamanagement
      fi

      #
      # ── Prowlarr ────────────────────────────────────────────────────
      #

      flaresolverr_host="http://127.0.0.1:8191/"

      # Upsert the "flare" Prowlarr tag and capture its integer ID
      existing_tags=$(curl -sf -H "X-Api-Key: $prowlarr_key" http://localhost:9696/api/v1/tag)
      flare_tag_id=$(echo "$existing_tags" | jq -r '.[] | select(.label == "flare") | .id')
      if [ -z "$flare_tag_id" ]; then
        flare_tag_id=$(jq -n '{label:"flare"}' \
          | curl -sf -X POST -H "X-Api-Key: $prowlarr_key" \
              -H "Content-Type: application/json" -d @- \
              http://localhost:9696/api/v1/tag | jq -r '.id')
        echo "Prowlarr: created tag 'flare' (id=$flare_tag_id)"
      fi

      proxies=$(curl -sf -H "X-Api-Key: $prowlarr_key" http://localhost:9696/api/v1/indexerProxy)
      flaresolverr_proxy=$(echo "$proxies" | jq -c '[.[] | select(.implementation == "FlareSolverr" or .name == "FlareSolverr")] | .[0]')

      if [ "$flaresolverr_proxy" = "null" ]; then
        echo "Prowlarr: adding FlareSolverr indexer proxy"
        jq -n --arg host "$flaresolverr_host" --argjson tag "$flare_tag_id" '{
          name:"FlareSolverr",
          fields:[
            {name:"host",value:$host},
            {name:"requestTimeout",value:60}
          ],
          implementationName:"FlareSolverr",implementation:"FlareSolverr",
          configContract:"FlareSolverrSettings",tags:[$tag]
        }' | curl -s -X POST -H "X-Api-Key: $prowlarr_key" \
            -H "Content-Type: application/json" -d @- \
            http://localhost:9696/api/v1/indexerProxy
      else
        current_host=$(echo "$flaresolverr_proxy" | jq -r '.fields[]? | select(.name == "host") | .value' | head -n1)
        current_enabled=$(echo "$flaresolverr_proxy" | jq -r '.enable // false')
        has_tag=$(echo "$flaresolverr_proxy" | jq --argjson tag "$flare_tag_id" '[.tags[] | select(. == $tag)] | length > 0')
        if [ -z "$current_host" ] || ! echo "$current_host" | grep -Eq '^https?://' || [ "$current_enabled" != "true" ] || [ "$has_tag" != "true" ]; then
          echo "Prowlarr: fixing FlareSolverr proxy host/enabled/tag state"
          flaresolverr_proxy_id=$(echo "$flaresolverr_proxy" | jq -r '.id')
          echo "$flaresolverr_proxy" | jq --arg host "$flaresolverr_host" --argjson tag "$flare_tag_id" '
            .name = "FlareSolverr"
            | .enable = true
            | .implementationName = "FlareSolverr"
            | .implementation = "FlareSolverr"
            | .configContract = "FlareSolverrSettings"
            | .tags = ((.tags // []) | if any(.[]; . == $tag) then . else . + [$tag] end)
            | .fields = (
                (.fields // [])
                | map(
                    if .name == "host" then .value = $host
                    elif .name == "requestTimeout" then .value = 60
                    elif .name == "tags" then empty
                    else .
                    end
                  )
                | (if any(.[]; .name == "host") then . else . + [{name:"host",value:$host}] end)
                | (if any(.[]; .name == "requestTimeout") then . else . + [{name:"requestTimeout",value:60}] end)
              )
          ' | curl -s -X PUT -H "X-Api-Key: $prowlarr_key" \
              -H "Content-Type: application/json" -d @- \
              "http://localhost:9696/api/v1/indexerProxy/$flaresolverr_proxy_id"
        fi
      fi

      apps=$(curl -sf -H "X-Api-Key: $prowlarr_key" http://localhost:9696/api/v1/applications)

      if ! echo "$apps" | jq -e '[.[].name] | contains(["Radarr"])' > /dev/null; then
        echo "Prowlarr: adding Radarr"
        jq -n --arg key "$radarr_key" '{
          name:"Radarr",syncLevel:"fullSync",
          fields:[
            {name:"prowlarrUrl",value:"http://localhost:9696"},
            {name:"baseUrl",value:"http://localhost:7878"},
            {name:"apiKey",value:$key},
            {name:"syncCategories",value:[2000,2010,2020,2030,2040,2045,2050,2060]}
          ],
          implementationName:"Radarr",implementation:"Radarr",
          configContract:"RadarrSettings",tags:[]
        }' | curl -s -X POST -H "X-Api-Key: $prowlarr_key" \
            -H "Content-Type: application/json" -d @- \
            http://localhost:9696/api/v1/applications
      fi

      apps=$(curl -sf -H "X-Api-Key: $prowlarr_key" http://localhost:9696/api/v1/applications)
      if ! echo "$apps" | jq -e '[.[].name] | contains(["Sonarr"])' > /dev/null; then
        echo "Prowlarr: adding Sonarr"
        jq -n --arg key "$sonarr_key" '{
          name:"Sonarr",syncLevel:"fullSync",
          fields:[
            {name:"prowlarrUrl",value:"http://localhost:9696"},
            {name:"baseUrl",value:"http://localhost:8989"},
            {name:"apiKey",value:$key},
            {name:"syncCategories",value:[5000,5010,5020,5030,5040,5045,5050]}
          ],
          implementationName:"Sonarr",implementation:"Sonarr",
          configContract:"SonarrSettings",tags:[]
        }' | curl -s -X POST -H "X-Api-Key: $prowlarr_key" \
            -H "Content-Type: application/json" -d @- \
            http://localhost:9696/api/v1/applications
      fi

      echo "ARR bootstrap complete"
    '';
  };

  # Jellyfin library bootstrap (film + series)
  systemd.services.jellyfin-library-bootstrap = {
    description = "Bootstrap Jellyfin film and series libraries";
    after = [ "jellyfin.service" ];
    wants = [ "jellyfin.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      set -euo pipefail
      base_url="http://127.0.0.1:8096"
      if ! ${pkgs.curl}/bin/curl --silent --fail "''${base_url}/Startup/Complete" > /dev/null; then
        echo "Jellyfin API not reachable; skipping"; exit 0
      fi
      [ ! -f /var/lib/jellyfin/bootstrap-api-key ] && { echo "No API key file; skipping"; exit 0; }
      api_key="$(${pkgs.coreutils}/bin/cat /var/lib/jellyfin/bootstrap-api-key)"
      auth="X-Emby-Token: ''${api_key}"
      libs="$(${pkgs.curl}/bin/curl --silent --fail -H "$auth" "''${base_url}/Library/VirtualFolders")"
      if ! echo "$libs" | ${pkgs.gnugrep}/bin/grep -q '"Path":"${filmRoot}"'; then
        ${pkgs.curl}/bin/curl --silent --fail -X POST -H "$auth" \
          --data-urlencode "name=Films" --data-urlencode "collectionType=movies" \
          --data-urlencode "paths=${filmRoot}" "''${base_url}/Library/VirtualFolders"
      fi
      if ! echo "$libs" | ${pkgs.gnugrep}/bin/grep -q '"Path":"${seriesRoot}"'; then
        ${pkgs.curl}/bin/curl --silent --fail -X POST -H "$auth" \
          --data-urlencode "name=Series" --data-urlencode "collectionType=tvshows" \
          --data-urlencode "paths=${seriesRoot}" "''${base_url}/Library/VirtualFolders"
      fi
    '';
  };

  # Ensure Seerr always has default Sonarr/Radarr servers for requests
  # from external clients that do not pass an explicit server override.
  systemd.services.seerr-defaults-bootstrap = {
    description = "Bootstrap Seerr default Sonarr/Radarr servers";
    after = [
      "seerr.service"
      "sonarr.service"
      "radarr.service"
      "graphical.target"
    ];
    wantedBy = [ "graphical.target" ];
    path = with pkgs; [
      sqlite
      coreutils
      bash
    ];
    serviceConfig = {
      Type = "oneshot";
      User = "seerr";
      Group = "seerr";
    };
    script = ''
      set -euo pipefail

      db="/var/lib/jellyseerr/config/db/db.sqlite3"

      # Give Seerr a short window to initialize its DB.
      for _ in $(seq 1 30); do
        [ -f "$db" ] && break
        sleep 2
      done

      if [ ! -f "$db" ]; then
        echo "Seerr DB not found; skipping defaults bootstrap"
        exit 0
      fi

      table_exists() {
        local table="$1"
        [ "$(sqlite3 "$db" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='$table';")" -gt 0 ]
      }

      column_exists() {
        local table="$1" col="$2"
        sqlite3 "$db" "PRAGMA table_info($table);" | awk -F'|' -v c="$col" '$2==c{found=1} END{exit !found}'
      }

      set_default_for_table() {
        local table="$1"

        if ! table_exists "$table"; then
          echo "Seerr table '$table' not found; skipping"
          return
        fi

        if ! column_exists "$table" "id" || ! column_exists "$table" "isDefault"; then
          echo "Seerr table '$table' missing id/isDefault columns; skipping"
          return
        fi

        local count
        count="$(sqlite3 "$db" "SELECT COUNT(*) FROM $table;")"
        if [ "$count" -eq 0 ]; then
          echo "Seerr table '$table' has no rows; skipping"
          return
        fi

        sqlite3 "$db" "UPDATE $table SET isDefault = 0;"

        if column_exists "$table" "is4k"; then
          sqlite3 "$db" "UPDATE $table SET isDefault = 1 WHERE id = (SELECT id FROM $table WHERE COALESCE(is4k, 0) = 0 ORDER BY id LIMIT 1);"
        fi

        sqlite3 "$db" "UPDATE $table SET isDefault = 1 WHERE id = (SELECT id FROM $table WHERE isDefault = 1 ORDER BY id LIMIT 1);"

        if [ "$(sqlite3 "$db" "SELECT COUNT(*) FROM $table WHERE isDefault = 1;")" -eq 0 ]; then
          sqlite3 "$db" "UPDATE $table SET isDefault = 1 WHERE id = (SELECT id FROM $table ORDER BY id LIMIT 1);"
        fi

        echo "Seerr default ensured for '$table'"
      }

      set_default_for_table "sonarr"
      set_default_for_table "radarr"
    '';
  };

  systemd.tmpfiles.rules = [
    "d ${mediaRoot}              0755 root root -"
    "d ${filmRoot}               2775 radarr media -"
    "d ${seriesRoot}             2775 sonarr media -"
    "d ${downloadsRoot}          2775 transmission media -"
    "d ${downloadsRoot}/completed 2775 transmission media -"
    "d ${downloadsRoot}/completed/radarr 2775 radarr media -"
    "d ${downloadsRoot}/completed/sonarr 2775 sonarr media -"
    "d ${downloadsRoot}/incomplete 2775 transmission media -"
    "d /var/lib/maintainerr 0750 1000 1000 -"
  ];

  # Maintainerr: automated watched-content lifecycle manager.
  # Connects to Jellyfin (watch history) and Sonarr/Radarr (delete via API)
  # so deletions unmonitor items and prevent re-downloads.
  systemd.services.podman-maintainerr.after = [
    "systemd-tmpfiles-setup.service"
    "systemd-tmpfiles-resetup.service"
  ];

  virtualisation.oci-containers.containers.maintainerr = {
    image = "ghcr.io/maintainerr/maintainerr:latest";
    ports = [ "6246:6246" ];
    volumes = [ "/var/lib/maintainerr:/opt/data" ];
    environment = {
      TZ = "Europe/Amsterdam";
    };
  };
}
