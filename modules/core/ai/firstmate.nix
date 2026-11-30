{ config, lib, pkgs, inputs, ... }:
let
  cfg = config.hakanssn.core.ai.firstmate;

  homeDir = config.home-manager.users.hakanssn.home.homeDirectory;
  firstmateDir = cfg.directory;
  backingDir = "${config.hakanssn.cachePrefix}/home/hakanssn/${lib.removePrefix "${homeDir}/" firstmateDir}";

  rev = inputs.firstmate.rev;
  gitUrl = "https://github.com/kunchenguid/firstmate.git";

  treehouse = pkgs.stdenv.mkDerivation rec {
    pname = "treehouse";
    version = "3.1.8";
    src = pkgs.fetchurl {
      url = "https://github.com/kunchenguid/treehouse/releases/download/v${version}/treehouse-v${version}-linux-amd64.tar.gz";
      hash = "sha256-vWIn2Qm6gEYmOuXU4HLMvPQwEMrJ1yibEmISZRDt/u0=";
    };
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    sourceRoot = ".";
    installPhase = ''
      install -Dm755 treehouse $out/bin/treehouse
    '';
  };

  toolchain = with pkgs; [ gh git jq tmux nodejs treehouse ];
in
{
  options.hakanssn.core.ai.firstmate = {
    enable = lib.mkEnableOption "firstmate agent crew distro";

    directory = lib.mkOption {
      type = lib.types.str;
      default = "${homeDir}/firstmate";
      description = "Writable operational location of the firstmate distro.";
    };

    backend = lib.mkOption {
      type = lib.types.enum [ "tmux" "herdr" "zellij" "orca" "cmux" "paseo" "rex" "t3code" "tern" "hc" ];
      default = "herdr";
      description = ''
        Crew session backend. Written to config/backend in the distro.
        An explicit value outranks runtime auto-detection.
      '';
    };
  };

  config = lib.mkIf (config.hakanssn.core.ai.enable && cfg.enable) {
    # Allow dynamically linked npm-installed binaries (e.g. no-mistakes) to run.
    programs.nix-ld.enable = true;

    hakanssn.core.zfs.homeCacheLinks = [ (lib.removePrefix "${homeDir}/" firstmateDir) ];

    home-manager.users.hakanssn = { config, ... }: {
      home.packages = toolchain;
      # Expose CLIs installed by pi-coding-agent's npm package manager.
      home.sessionPath = [ "${homeDir}/.pi/agent/npm/node_modules/.bin" ];
      programs.pi-coding-agent.settings.packages = [
        "npm:tasks-axi"
        "npm:gh-axi"
        "npm:quota-axi"
        "npm:lavish-axi"
        "npm:no-mistakes"
      ];

      home.activation.firstmate = config.lib.dag.entryAfter [ "writeBoundary" ] ''
        # On the switch that adds the bind mount, activation runs before the
        # mount exists; write to the backing dir so the mount doesn't shadow it.
        if [[ "$(${pkgs.util-linux}/bin/findmnt -T "${firstmateDir}" -n -o TARGET 2>/dev/null)" == "${firstmateDir}" ]]; then
          fmTarget="${firstmateDir}"
        else
          fmTarget="${backingDir}"
          run mkdir -p "$fmTarget"
        fi
        fmState="$fmTarget/state"

        distroSource="${inputs.firstmate}"
        distroMarker="$fmState/.distro-source"
        receiveMarker="$fmState/.distro-receive"
        installed="$(cat "$distroMarker" 2>/dev/null || echo unknown)"

        if [[ ! -f "$fmTarget/AGENTS.md" ]]; then
          run mkdir -p "$fmTarget"
          run cp -R "$distroSource"/. "$fmTarget/"
          installed="$distroSource"
        elif [[ "$installed" != "$distroSource" ]]; then
          if [[ -f "$receiveMarker" ]]; then
            verboseEcho "re-delivering firstmate from $distroSource"
            run cp -R "$distroSource"/. "$fmTarget/"
            installed="$distroSource"
          else
            echo "firstmate: pinned distro $distroSource differs from installed $installed;" \
                 "create $receiveMarker to re-deliver"
          fi
        fi

        run chmod -R u+w "$fmTarget"
        run mkdir -p "$fmState"
        run bash -c "printf '%s\n' '$installed' > \"$distroMarker\""

        # Store tree has no .git; firstmate's self-repo gate refuses dispatches
        # without full history (bin/fm-role-lib.sh).
        gitDir="$fmTarget/.git"
        git="${pkgs.git}/bin/git"
        head="$("$git" -C "$fmTarget" rev-parse HEAD 2>/dev/null || true)"
        root="$("$git" -C "$fmTarget" rev-list --max-parents=0 HEAD 2>/dev/null || true)"
        shallow="$("$git" -C "$fmTarget" rev-parse --is-shallow-repository 2>/dev/null || true)"
        if [[ ! -d "$gitDir" ]]; then
          run "$git" init -q "$fmTarget"
        fi
        if [[ ! -d "$gitDir" || "$head" != "${rev}" || -z "$root" || "$shallow" == true ]]; then
          run env GIT_TERMINAL_PROMPT=0 \
            GIT_SSL_CAINFO="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" \
            SSL_CERT_FILE="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" \
            "$git" -C "$fmTarget" fetch -q --no-tags "${gitUrl}" "${rev}"
          run "$git" -C "$fmTarget" update-ref refs/heads/main "${rev}"
          run "$git" -C "$fmTarget" symbolic-ref HEAD refs/heads/main
          run rm -f "$gitDir/FETCH_HEAD" "$gitDir/ORIG_HEAD" "$gitDir/shallow"
          run "$git" -C "$fmTarget" read-tree HEAD
        fi
        head="$("$git" -C "$fmTarget" rev-parse HEAD 2>/dev/null || true)"
        root="$("$git" -C "$fmTarget" rev-list --max-parents=0 HEAD 2>/dev/null || true)"
        if [[ "$head" != "${rev}" || -z "$root" ]]; then
          echo "firstmate: could not provision git history at ${rev}; the publication gate would refuse dispatches" >&2
          exit 1
        fi

        run mkdir -p "$fmTarget/config"
        run bash -c "printf '%s\n' '${cfg.backend}' > \"$fmTarget/config/backend\""
      '';
    };
  };
}
