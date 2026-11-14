{
  config,
  pkgs,
  lib,
  nixpkgs-unstable,
  ...
}:

let
  unstable = import nixpkgs-unstable { inherit (pkgs.stdenv.hostPlatform) system; };
  storageMountPoint = config.bastiaan.storage.mountPoint;
  collaboraInternalUrl = "http://127.0.0.1:9980";
  collaboraLocalUrl = "http://desktop.local";
  collaboraTailscaleUrl = "https://desktop.eel-pinecone.ts.net";
  collaboraProxyHeaders = ''
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto https;
    proxy_set_header X-Forwarded-Host $host;
    proxy_set_header X-Forwarded-Server $hostname;
  '';
in

{
  services.nextcloud = {
    package = pkgs.nextcloud34;
    enable = true;
    hostName = "desktop.eel-pinecone.ts.net";
    https = true;
    home = "/mnt/storage/nas/Nextcloud";
    datadir = "/mnt/storage/nas/Nextcloud";
    configureRedis = true;
    database.createLocally = false;
    appstoreEnable = false;
    extraAppsEnable = true;
    extraApps = {
      inherit (config.services.nextcloud.package.packages.apps) richdocuments;
      inherit (unstable.nextcloud34Packages.apps) memories;
    };
    settings = {
      allow_local_remote_servers = true;
      updatechecker = false;
      "upgrade.disable-web" = true;
      trusted_domains = [
        "desktop"
        "desktop.local"
        "192.168.1.88"
        "localhost"
        "::1"
        "127.0.0.1"
        "desktop.eel-pinecone.ts.net"
        "*.ts.net"
      ];
      trusted_proxies = [
        "127.0.0.1"
        "::1"
      ];
      overwriteprotocol = "https";
    };
    config = {
      dbtype = "pgsql";
      dbhost = "localhost";
      dbuser = "nextcloud";
      dbname = "nextcloud";
      dbpassFile = "/mnt/storage/nas/Nextcloud/dbpass";
      adminuser = "admin";
      adminpassFile = "/mnt/storage/nas/Nextcloud/adminpass";
    };
  };

  services.collabora-online = {
    enable = true;
    aliasGroups = [
      {
        host = collaboraLocalUrl;
        aliases = [
          "http://desktop"
          "http://192.168.1.88"
          "http://localhost"
          "http://127.0.0.1"
          collaboraTailscaleUrl
        ];
      }
      {
        host = collaboraTailscaleUrl;
        aliases = [
          collaboraLocalUrl
          "http://desktop"
          "http://192.168.1.88"
          "http://localhost"
          "http://127.0.0.1"
        ];
      }
    ];
    settings = {
      server_name = "desktop.eel-pinecone.ts.net";
      ssl = {
        enable = false;
        termination = true;
      };

      # Restrict WOPI requests to Nextcloud instance only.
      # These are the addresses from which Nextcloud will request documents.
      storage.wopi = {
        "@allow" = true;
        host = [
          "127.0.0.1"
          "localhost"
          "192.168.1.88"
          "desktop"
          "desktop.local"
          "desktop.eel-pinecone.ts.net"
        ];
      };
    };
  };

  systemd.services.nextcloud-setup = {
    postStart = ''
      tailscale_ipv4="$(${pkgs.tailscale}/bin/tailscale status --json 2>/dev/null | ${pkgs.jq}/bin/jq -r '.Self.TailscaleIPs[]? | select(test("^[0-9.]+$"))' | head -n1)"
      wopi_allowlist="127.0.0.1,::1,192.168.1.88,desktop.eel-pinecone.ts.net"
      if [ -n "$tailscale_ipv4" ]; then
        wopi_allowlist="$wopi_allowlist,$tailscale_ipv4"
      fi

      ${config.services.nextcloud.occ}/bin/nextcloud-occ config:app:set \
        memories maps_tile_server \
        --value="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
      ${config.services.nextcloud.occ}/bin/nextcloud-occ richdocuments:activate-config \
        --wopi-url="${collaboraInternalUrl}"
      ${config.services.nextcloud.occ}/bin/nextcloud-occ config:app:set \
        richdocuments public_wopi_url \
        --value="${collaboraTailscaleUrl}"
      ${config.services.nextcloud.occ}/bin/nextcloud-occ config:app:set \
        richdocuments wopi_allowlist \
        --value="$wopi_allowlist"
      ${config.services.nextcloud.occ}/bin/nextcloud-occ config:app:delete \
        richdocuments wopi_callback_url || true
      ${config.services.nextcloud.occ}/bin/nextcloud-occ config:app:delete \
        richdocuments disable_certificate_verification || true
    '';
  };

  # Ensure the writable store-apps directory exists on the ZFS dataset.
  # The Nextcloud module creates this via tmpfiles, but if the dataset is
  # new or was recreated, the directory won't exist and nextcloud-setup fails.
  systemd.tmpfiles.rules = [
    "d /mnt/storage/nas/Nextcloud/store-apps 0750 nextcloud nextcloud -"
  ];

  # Ensure cron cannot run before initial Nextcloud setup is complete.
  systemd.services.nextcloud-cron = {
    requires = [ "nextcloud-setup.service" ];
    after = [
      "nextcloud-setup.service"
      "zfs-import.target"
      "zfs-mount.service"
    ];
    unitConfig.RequiresMountsFor = [ storageMountPoint ];
  };

  # Ensure setup runs after tmpfiles has created the writable store-apps directory,
  # avoiding a race condition during nixos-rebuild switch activation.
  systemd.services.nextcloud-setup = {
    after = [
      "systemd-tmpfiles-setup.service"
      "systemd-tmpfiles-resetup.service"
      "zfs-import.target"
      "zfs-mount.service"
    ];
    unitConfig.RequiresMountsFor = [ storageMountPoint ];
  };

  services.nginx.virtualHosts.${config.services.nextcloud.hostName} = {
    serverAliases = [
      "desktop"
      "desktop.local"
      "localhost"
      "127.0.0.1"
      "192.168.1.88"
      "desktop.eel-pinecone.ts.net"
      "*.ts.net"
    ];
    locations = {
      "^~ /browser" = {
        proxyPass = "http://127.0.0.1:9980";
        recommendedProxySettings = false;
        extraConfig = ''
          ${collaboraProxyHeaders}
        '';
      };
      "= /hosting/discovery" = {
        proxyPass = "http://127.0.0.1:9980/hosting/discovery";
        recommendedProxySettings = false;
        extraConfig = ''
          ${collaboraProxyHeaders}
        '';
      };
      "= /hosting/capabilities" = {
        proxyPass = "http://127.0.0.1:9980/hosting/capabilities";
        recommendedProxySettings = false;
        extraConfig = ''
          ${collaboraProxyHeaders}
        '';
      };
      "^~ /cool" = {
        proxyPass = "http://127.0.0.1:9980";
        proxyWebsockets = true;
        recommendedProxySettings = false;
        extraConfig = ''
          proxy_read_timeout 36000s;
          proxy_buffering off;
          ${collaboraProxyHeaders}
        '';
      };
    };
  };

  systemd.services."phpfpm-nextcloud".unitConfig.RequiresMountsFor = [ storageMountPoint ];

  services.postgresql = {
    enable = true;
    dataDir = "/mnt/storage/nas/NextcloudDB";
    ensureDatabases = [ "nextcloud" ];
    ensureUsers = [
      {
        name = "nextcloud";
        ensureDBOwnership = true;
      }
    ];
  };

}
