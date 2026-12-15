{
  config,
  pkgs,
  lib,
  ...
}:

{
  # Force overwrite existing fish config
  xdg.configFile."fish/config.fish".force = true;

  programs.fish = {
    enable = true;

    # Shell aliases
    shellAliases = {
      # Navigation
      ".." = "cd ..";
      "..." = "cd ../..";
      "...." = "cd ../../..";

      # Modern replacements
      ls = "eza";
      ll = "eza -la";
      la = "eza -a";
      lt = "eza --tree";
      cat = "bat";

      # Git shortcuts
      g = "git";
      ga = "git add";
      gau = "git add -u";
      gb = "git branch";
      gco = "git checkout";
      gcm = "git commit -m";
      gs = "git status";
      gd = "git diff";
      gl = "git log --oneline -20";
      gp = "git pull";
      pew = "git push";

      # Editor
      v = "nvim";
      vim = "nvim";

      # Safety
      rm = "rm -i";
      cp = "cp -i";
      mv = "mv -i";
    };

    functions = {
      # Push current branch and set upstream
      pub = "git push --set-upstream origin (git branch --show-current)";

      # Export KEY=VALUE lines from a dotenv file into the current shell
      envsource = ''
        for line in (grep -v '^#' $argv)
          set item (string split -m 1 '=' $line)
          set -gx $item[1] $item[2]
          echo "Exported key $item[1]"
        end
      '';

      # Create a new branch and check it out
      gn = ''
        git branch $argv[1]
        git checkout $argv[1]
      '';

      # Squash all commits since branching off, then force-push
      # Usage: gsquash "feat: message" [base-branch]
      gsquash = ''
        set -l base_branch main
        if test (count $argv) -ge 2
          set base_branch $argv[2]
        end
        git fetch origin
        git pull origin (git branch --show-current)
        git reset --soft origin/$base_branch
        git commit -m "$argv[1]"
        git push --force-with-lease origin (git branch --show-current)
      '';
    };

    # Environment variables
    shellInit = ''
      if test -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
        source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
      end

      # Ensure nix profile is in PATH early (needed for GUI-launched terminals)
      if test -d ~/.nix-profile/bin
        fish_add_path --prepend ~/.nix-profile/bin
      end

      # Editor
      set -gx EDITOR nvim
      set -gx VISUAL nvim

      # Colors (do not clobber TERM: Ghostty and other emulators set the right terminfo;
      # forcing xterm-256color breaks Neovim/cmdline and other full-screen TUIs.)
      if test -z "$TERM" || test "$TERM" = dumb
        set -gx TERM xterm-256color
      end
      set -gx LS_COLORS "di=38;5;27:fi=38;5;7:ln=38;5;51:ex=38;5;9:"

      # Disable fish greeting
      set -g fish_greeting
    '';

    # Interactive shell config
    interactiveShellInit = lib.mkMerge [
      ''
        # Bobthefish theme settings
        set -g theme_display_git yes
        set -g theme_display_git_dirty yes
        set -g theme_display_git_untracked yes
        set -g theme_display_git_ahead_verbose yes
        set -g theme_display_git_dirty_verbose yes
        set -g theme_display_git_stashed_verbose yes
        set -g theme_display_git_default_branch yes
        set -g theme_git_default_branches master main
        set -g theme_show_exit_status yes
        set -g theme_color_scheme dark
        set -g theme_nerd_fonts yes

        # FZF key bindings (if fzf.fish is available)
        if type -q fzf_configure_bindings
          fzf_configure_bindings --directory=\cf --git_log=\cl --git_status=\cs --processes=\cp
        end

        # npm global prefix (avoids installing into read-only Nix store)
        set -gx NPM_CONFIG_PREFIX $HOME/.npm-global
        if test -d $HOME/.npm-global/bin
          fish_add_path $HOME/.npm-global/bin
        end

        # Cargo/Rust
        if test -d $HOME/.cargo/bin
          fish_add_path $HOME/.cargo/bin
        end

        # Homebrew (macOS)
        if test -d /opt/homebrew/bin
          fish_add_path /opt/homebrew/bin
        end
        # Cursor CLU
        if test -d $HOME/.local/bin
          fish_add_path --prepend $HOME/.local/bin
        end

        # Fiberplane
        if test -d $HOME/.fiberplane/bin
          fish_add_path $HOME/.fiberplane/bin
        end

        # .NET (Homebrew) and global dotnet tools
        if test -d /opt/homebrew/opt/dotnet/libexec
          set -gx DOTNET_ROOT /opt/homebrew/opt/dotnet/libexec
        end
        if test -d $HOME/.dotnet/tools
          fish_add_path $HOME/.dotnet/tools
        end

      ''
      # Runs after the hosts' mkAfter `brew shellenv` so OpenCode v2 shadows any Homebrew opencode
      (lib.mkOrder 2000 ''
        if test -d $HOME/.opencode/bin
          fish_add_path --global --move --prepend --path $HOME/.opencode/bin
        end
      '')
    ];

    # Plugins
    plugins = [
      {
        name = "bobthefish";
        src = pkgs.fishPlugins.bobthefish.src;
      }
      {
        name = "fzf.fish";
        src = pkgs.fishPlugins.fzf-fish.src;
      }
      {
        name = "done";
        src = pkgs.fishPlugins.done.src;
      }
    ];
  };

  programs.direnv = {
    enable = true;
    enableFishIntegration = true;
    nix-direnv.enable = true;
  };

  # FZF
  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
  };

  # Zoxide (smart cd)
  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
  };
}
