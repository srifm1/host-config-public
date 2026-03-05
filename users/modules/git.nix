# Git Configuration Module
# No global user/email - set per-repo as needed

{ config, pkgs, lib, ... }:

{
  config = {
    programs.git = {
      enable = true;

      # No global user/email - use per-repo config

      # Default settings
      settings = {
        init.defaultBranch = "main";

        # Enable Git rerere (reuse recorded resolution)
        rerere.enabled = true;

        # Configure pull behavior
        pull.rebase = false;

        # Better diff display
        diff.algorithm = "histogram";

        # Improved merge conflict style
        merge.conflictStyle = "zdiff3";

        # URL shortcuts
        url = {
          "git@github.com:".insteadOf = "gh:";
          "git@gitlab.com:".insteadOf = "gl:";
        };

        # Color configuration
        color = {
          ui = "auto";
          diff = {
            meta = "yellow bold";
            frag = "magenta bold";
            old = "red";
            new = "green";
          };
        };

        # Core settings
        core = {
          autocrlf = "input";
          editor = "nvim";
        };

        # Push configuration
        push = {
          default = "current";
          autoSetupRemote = true;
        };

        # Git aliases
        alias = {
          st = "status";
          co = "checkout";
          br = "branch";
          ci = "commit";
          unstage = "reset HEAD --";
          last = "log -1 HEAD";
          visual = "!gitk";
          lg = "log --color --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit";
          lga = "log --color --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit --all";
          last-files = "diff-tree --no-commit-id --name-only -r HEAD";
          amend = "commit --amend --no-edit";
          cm = "commit -m";
          ac = "!git add -A && git commit -m";
          undo = "reset HEAD~1 --mixed";
          recent = "branch --sort=-committerdate";
        };
      };

      # Global ignores
      ignores = [
        # OS generated
        ".DS_Store"
        "Thumbs.db"

        # Editor files
        "*.swp"
        "*.swo"
        "*~"
        ".idea/"
        ".vscode/"

        # Build artifacts
        "*.log"
        "*.pid"
        "*.seed"
        "node_modules/"
        "dist/"
        "build/"

        # Environment files
        ".env"
        ".env.local"
        ".env.*.local"

        # Python
        "__pycache__/"
        "*.py[cod]"
        "*$py.class"
        ".venv/"
        "venv/"

        # Nix
        "result"
        "result-*"
      ];
    };
  };
}
