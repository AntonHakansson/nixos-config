{ config, pkgs, ... }: {
  imports = [ ./hardware.nix ];

  networking.hostName = "gattsu";
  networking.hostId = "96a2d6d5";

  hakanssn = {
    stateVersion = "21.11";
    core = {
      zfs = {
        encrypted = true;
        rootDataset = "rpool/local/root";
        backups  = [
          {
            path = "rpool/safe/data";
            remotePath = "rpool/recv/gattsu/safe/data";
            location = "localhost";
          }];
      };
      emacs.enable = true;
      ai.enable = true;
    };
    development = {
      enable = true;
      git.email = "anton.hakansson98@gmail.com";
    };
    graphical = {
      enable = true;
      syncthing.enable = true;
      media.anki.enable = true;
      niri.enable = true;
      games.enable = true;
    };
  };

  # Virtual machines
  # virtualisation.libvirtd.enable = true;
  # environment.systemPackages = [ pkgs.virt-manager ];
  # users.users.hakanssn.extraGroups = [ "libvirtd" ];
  # hakanssn.core.zfs.systemCacheLinks = [ "/var/lib/libvirt/" ];

  # Distrobox
  virtualisation.podman.enable = true;
  environment.systemPackages = [ pkgs.distrobox pkgs.signal-desktop ];

  # Tailscale: reach sshd (standard OpenSSH, not Tailscale SSH) from a phone
  services.tailscale.enable = true;
  hakanssn.core.zfs.systemDataLinks = [ "/var/lib/tailscale" ];
  networking.firewall = {
    trustedInterfaces = [ "tailscale0" ];
    allowedUDPPorts = [ config.services.tailscale.port ];
    checkReversePath = "loose";
  };

  # Disable auto-upgrade
  system.autoUpgrade.enable = false;

  # Enable OpenTabletDriver
  hardware.opentabletdriver.enable = true;
  hakanssn.core.zfs.homeCacheLinks = [ ".config/OpenTabletDriver/" ];
}
