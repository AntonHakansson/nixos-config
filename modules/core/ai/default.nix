{ config, lib, pkgs, ... }:
let
  # Wrap pi-coding-agent to resolve libasound + libpipewire for /voice.
  pi-with-audio = pkgs.symlinkJoin {
    inherit (pkgs.pi-coding-agent) meta;
    name = "pi-coding-agent-with-audio-${pkgs.pi-coding-agent.version}";
    paths = [ pkgs.pi-coding-agent ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/pi \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ pkgs.alsa-lib pkgs.pipewire ]}
    '';
  };
in
{
  imports = [ ./firstmate.nix ];

  options.hakanssn.core.ai.enable = lib.mkEnableOption "ai";

  config = lib.mkIf config.hakanssn.core.ai.enable {
    hakanssn.core.zfs.homeCacheLinks = [
      ".pi"
      # herdr: session/workspace layout + agent-detection state. Sockets inside
      # are per-boot anyway, but recovery reconciles against the layout.
      ".config/herdr"
      ".local/state/herdr"
    ];
    hakanssn.core.ai.firstmate.enable = lib.mkDefault true;

    home-manager.users.hakanssn = { ... }: {
      programs.herdr = {
        enable = true;
        settings = {
          onboarding = false;
          ui = {
            status_indicators = "symbols";
            toast.delivery = "system";
            sound.enabled = false;
          };
          keys = {
            cycle_pane_next = [ "prefix+tab" "prefix+o" ];
            # prefix+o is its default key; unbind so the cycle binding is unambiguous.
            open_notification_target = "";
          };
        };
      };
      programs.pi-coding-agent = {
        enable = true;
        package = pi-with-audio;
        extraPackages = [ pkgs.nodejs pkgs.bun pkgs.python3 ];

        settings = {
          defaultProvider = "ollama-cloud";
          defaultModel = "kimi-k3";
          defaultThinkingLevel = "off";
          theme = "dark";
          hideThinkingBlock = true;
          packages = [
            "npm:pi-ollama-cloud"
            "npm:pi-web-access"
            "npm:@juicesharp/rpiv-voice"
            "npm:@juicesharp/rpiv-ask-user-question"
            "npm:pi-hermes-memory"
          ];
        };
      };

      # Declarative skills and extensions from ./pi/
      home.file.".pi/agent/AGENTS.md".source = ./pi/AGENTS.md;
    };
  };
}
