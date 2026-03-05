# Bash Shell Configuration Module
# Identity-agnostic - uses config.home.* for paths

{ config, pkgs, lib, ... }:

{
  options.my.profile.flakePath = lib.mkOption {
    type = lib.types.str;
    default = "${config.home.homeDirectory}/localcode/flake";
    description = "Path to the system flake for rebuild aliases";
  };

  config = {
  # Enable direnv for automatic nix shell loading
  programs.direnv = {
    enable = true;
    enableBashIntegration = true;
    nix-direnv.enable = true;
  };

  programs.bash = {
    enable = true;

    # Shell aliases - shortcuts for common commands
    shellAliases = {
      # Archive extraction
      untar = "tar -xzvf";

      # SSH with proper terminal support
      ssh = "TERM=xterm-256color ssh";

      # Editor shortcuts
      vim = "nvim";
      vi = "nvim";

      # Quick config reload (adapted for Home Manager)
      bashrc = "vim ~/.bashrc && source ~/.bashrc";
      hmswitch = "home-manager switch";

      # Safety aliases to prevent data loss
      rm = ''echo "Use trash-cli (alias rmt) instead of rm"'';
      rmt = "trash-put";

      # Navigation shortcuts
      ".." = "cd ..";
      "..." = "cd ../..";
      ll = "ls -la";
      la = "ls -A";
      l = "ls -CF";

      # Git shortcuts
      gs = "git status";
      ga = "git add";
      gc = "git commit";
      gp = "git push";
      gl = "git log --oneline --graph";

      # System shortcuts - uses dynamic hostname
      rebuild = "sudo nixos-rebuild switch --flake ${config.my.profile.flakePath}#$(hostname)";
      update = "sudo nixos-rebuild switch --upgrade --flake ${config.my.profile.flakePath}#$(hostname)";

      # Quick navigation to flake directory
      flake = "cd ${config.my.profile.flakePath}";
    };

    # Bash-specific settings
    bashrcExtra = ''
      # Disable flow control (Ctrl+S/Ctrl+Q)
      stty -ixon

      # Better history management
      export HISTCONTROL=ignoreboth:erasedups
      export HISTSIZE=10000
      export HISTFILESIZE=20000
      shopt -s histappend

      # Enable vi mode in bash
      set -o vi

      # Python virtual environment helper
      activatevenv() {
          local venv_dir=$(find . -maxdepth 3 -type f -path "*/bin/activate" 2>/dev/null | head -n 1)
          if [[ -n $venv_dir ]]; then
              source "$venv_dir"
              echo "Activated virtual environment: $(dirname $(dirname $venv_dir))"
          else
              echo "Virtual environment not found in current directory tree."
          fi
      }

      # Python dependency helper
      addpydep() {
          if [ -z "$1" ]; then
              echo "Usage: addpydep <package_name>"
              return 1
          fi

          if [[ -z "$VIRTUAL_ENV" ]]; then
              echo "Warning: No virtual environment activated. Consider running 'activatevenv' first."
              read -p "Continue anyway? (y/N) " -n 1 -r
              echo
              if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                  return 1
              fi
          fi

          pip install "$1"

          version=$(pip show "$1" 2>/dev/null | grep Version | cut -d ' ' -f 2)

          if [[ -z "$version" ]]; then
              echo "Failed to get version for $1"
              return 1
          fi

          touch requirements.txt

          if grep -q "^$1==" requirements.txt; then
              sed -i "s/^$1==.*/$1==$version/" requirements.txt
              echo "Updated $1==$version in requirements.txt"
          else
              echo "$1==$version" >> requirements.txt
              echo "Added $1==$version to requirements.txt"
          fi
      }

      # Quick directory navigation to config files
      config() {
          if [ -z "$1" ]; then
              cd ~/.config/
          else
              cd ~/.config/"$1"
          fi
      }

      # Git branch parser for prompt
      parse_git_branch() {
          git branch 2> /dev/null | sed -e '/^[^*]/d' -e 's/* \(.*\)/ (\1)/'
      }

      # Nix shell indicator
      nix_shell_indicator() {
          if [[ -n "$IN_NIX_SHELL" ]]; then
              echo " [nix]"
          fi
      }

      # Colorful prompt with git branch and nix indicator
      PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[33m\]$(parse_git_branch)\[\033[35m\]$(nix_shell_indicator)\[\033[00m\]\$ '

      # Enable bash completion
      if [ -f /run/current-system/sw/share/bash-completion/bash_completion ]; then
          . /run/current-system/sw/share/bash-completion/bash_completion
      fi
    '';

    # Initialize interactive shell
    initExtra = ''
      export EDITOR=nvim
      export VISUAL=nvim

      # Enable color support
      if [ -x /usr/bin/dircolors ]; then
          test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
          alias ls='ls --color=auto'
          alias grep='grep --color=auto'
          alias fgrep='fgrep --color=auto'
          alias egrep='egrep --color=auto'
      fi
    '';
  };
  }; # close config
}
