            {
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
{
  home.packages = [
    pkgs.kdePackages.ktorrent
  ];

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "application/x-bittorrent" = "org.kde.ktorrent.desktop";
      "application/x-torrent" = "org.kde.ktorrent.desktop";
    };
  };

  home.activation.ktorrentSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mkdir -p ${lib.escapeShellArg config.xdg.configHome}
    ${pkgs.crudini}/bin/crudini --set ${lib.escapeShellArg "${config.xdg.configHome}/ktorrentrc"} downloads useSaveDir true
    ${pkgs.crudini}/bin/crudini --set ${lib.escapeShellArg "${config.xdg.configHome}/ktorrentrc"} downloads saveDir ${lib.escapeShellArg "${osConfig.bastiaan.storage.mountPoint}/nas/New Music"}
    ${pkgs.crudini}/bin/crudini --set ${lib.escapeShellArg "${config.xdg.configHome}/ktorrentrc"} downloads useCompletedDir false
  '';
}
