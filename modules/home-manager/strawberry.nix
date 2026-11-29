{
  config,
  pkgs,
  lib,
  osConfig,
  ...
}:
let
  storageMountPoint = lib.attrByPath [ "bastiaan" "storage" "mountPoint" ] null osConfig;
  collectionPath = lib.optionalString (storageMountPoint != null) "${storageMountPoint}/nas/Music";
  strawberryDbDir = "${config.xdg.dataHome}/strawberry/strawberry";
  strawberryDbPath = "${strawberryDbDir}/strawberry.db";
  strawberryConfPath = "${config.xdg.configHome}/strawberry/strawberry.conf";
in
{
  home.packages = [
    pkgs.strawberry
  ];

  home.activation.strawberryCollection = lib.mkIf (storageMountPoint != null) (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      mkdir -p "${strawberryDbDir}"

      if [ -f "${strawberryDbPath}" ]; then
        hasSchemaVersionTable="$(${pkgs.sqlite}/bin/sqlite3 "${strawberryDbPath}" "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'schema_version';")"

        if [ "$hasSchemaVersionTable" != "1" ]; then
          mv "${strawberryDbPath}" "${strawberryDbPath}.invalid-schema"
          rm -f "${strawberryDbPath}-shm" "${strawberryDbPath}-wal"
        fi
      fi

      if [ -f "${strawberryDbPath}" ]; then
        ${pkgs.sqlite}/bin/sqlite3 "${strawberryDbPath}" "UPDATE directories SET subdirs = 1 WHERE path = '${collectionPath}'; INSERT INTO directories (path, subdirs) SELECT '${collectionPath}', 1 WHERE NOT EXISTS (SELECT 1 FROM directories WHERE path = '${collectionPath}');"
      fi
    ''
  );

  home.activation.strawberrySettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p "$(dirname "${strawberryConfPath}")"
    touch "${strawberryConfPath}"

    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" Collection startup_scan false
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" Collection skip_articles_for_albums true
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" Collection group_by1 3
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" Collection group_by2 0
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" Collection group_by3 0
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" Collection group_by_version 1
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" Covers types 'art_embedded, art_unset, art_manual, art_automatic'
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" Covers save_type 3
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" OrganizeDialog format '%albumartist/%album/%disc-%track %title.%extension'
    ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" OrganizeDialog replace_spaces false
    ${lib.optionalString (storageMountPoint != null) ''
      ${pkgs.crudini}/bin/crudini --set "${strawberryConfPath}" OrganizeDialog destination "${collectionPath}"
    ''}
  '';

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "audio/mpeg" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/flac" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/ogg" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/wav" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/x-wav" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/mp4" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/aac" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/x-vorbis+ogg" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/x-opus+ogg" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/x-ms-wma" = "org.strawberrymusicplayer.strawberry.desktop";
      "audio/x-aiff" = "org.strawberrymusicplayer.strawberry.desktop";
    };
  };
}
