# Custom Scripts Module
# Identity-agnostic user scripts

{ config, pkgs, lib, ... }:

let
  videPython = pkgs.python3.withPackages (ps: [ ps.i3ipc ]);

  # Generate a vide-open script for a given direction (left/right) and mark letter (l/r)
  mkVideOpen = { direction, mark }: pkgs.writeShellScriptBin "vide-open-${direction}" ''
    if [ -z "$1" ]; then
      echo "Usage: vide-open-${direction} <file>" >&2
      exit 1
    fi

    # Find any mark matching ${mark}[0-9]+ and get the highest number
    TREE=$(swaymsg -t get_tree)
    MARKS=$(echo "$TREE" | ${pkgs.jq}/bin/jq -r '.. | .marks? // empty | .[]' | grep -E '^${mark}[0-9]+$' | sort -t'${mark}' -k2 -n)

    if [ -z "$MARKS" ]; then
      echo "No ${direction} editor marks found (${mark}0, ${mark}1, etc). Is vide running?" >&2
      exit 1
    fi

    # Get the first mark to focus its parent
    FIRST_MARK=$(echo "$MARKS" | head -1)
    # Get the highest number for incrementing
    LAST_MARK=$(echo "$MARKS" | tail -1)
    LAST_NUM=''${LAST_MARK#${mark}}
    NEXT_NUM=$((LAST_NUM + 1))

    # Focus the marked container (this focuses within the tabbed parent)
    swaymsg "[con_mark=\"$FIRST_MARK\"] focus"

    # Open new terminal with nvim (alacritty.toml handles font/colors)
    alacritty -e nvim "$1" &

    # Wait for new window and mark it
    sleep 0.3
    swaymsg "mark ${mark}$NEXT_NUM"
  '';
in
{
  home.packages = [
    # Available via module-library overlay
    pkgs.mdsway
    pkgs.mdsway-daemon
    pkgs.markdown-viewer

    # VIDE (Visual Interface Development Environment) - workspace layout setup for sway
    (pkgs.writeScriptBin "vide" ''
      #!${videPython}/bin/python3
      import i3ipc
      import subprocess
      import sys
      from time import sleep
      import os
      import shlex

      # Configuration - alacritty.toml handles font/colors now

      # Get the project directory from the environment variable
      tgt_dir = os.environ.get('PROJECT_DIR', os.getcwd())

      # Create the connection to the i3 IPC
      i3 = i3ipc.Connection()

      # Workspace-isolated container registry
      workspace_containers = {}  # {workspace_name: {container_name: id}}

      def get_current_workspace():
          return i3.get_tree().find_focused().workspace()

      def get_workspace_registry():
          """Get or create container registry for current workspace."""
          ws_name = get_current_workspace().name
          if ws_name not in workspace_containers:
              workspace_containers[ws_name] = {'names': {}, 'ids': {}}
          return workspace_containers[ws_name]

      def wait_for_new_container(initial_count, timeout_seconds=10):
          """Wait for a new container to appear, with timeout."""
          elapsed = 0
          while len(get_current_workspace().leaves()) == initial_count:
              sleep(0.01)
              elapsed += 0.01
              if elapsed > timeout_seconds:
                  print(f"Warning: Timed out waiting for container to appear", file=sys.stderr)
                  return False
          return True

      def open_terminal():
          num_containers = len(get_current_workspace().leaves())
          cmd = f"swaymsg exec 'alacritty --working-directory {shlex.quote(tgt_dir)} -e bash -c \"export PROJECT_DIR={shlex.quote(tgt_dir)}; exec bash\"'"
          subprocess.run(cmd, shell=True)
          wait_for_new_container(num_containers)

      def open_vifm():
          num_containers = len(get_current_workspace().leaves())
          cmd = f"swaymsg exec 'alacritty -e bash -c \"export PROJECT_DIR={shlex.quote(tgt_dir)}; exec vifm {shlex.quote(tgt_dir)}\"'"
          subprocess.run(cmd, shell=True)
          wait_for_new_container(num_containers)

      def open_lazygit():
          num_containers = len(get_current_workspace().leaves())
          cmd = f"swaymsg exec 'alacritty -e bash -c \"export PROJECT_DIR={shlex.quote(tgt_dir)}; exec lazygit -p {shlex.quote(tgt_dir)}\"'"
          subprocess.run(cmd, shell=True)
          wait_for_new_container(num_containers)

      def set_focus(id):
          i3.command('[con_id="{}"] focus'.format(id))
          elapsed = 0
          while i3.get_tree().find_focused().id != id and elapsed < 5:
              sleep(0.01)
              elapsed += 0.01

      def register_container(name, id=None):
          """Register container in current workspace's namespace."""
          registry = get_workspace_registry()
          if id is None:
              for container in get_current_workspace().leaves():
                  if container.id not in registry['ids']:
                      registry['names'][name] = container.id
                      registry['ids'][container.id] = name
                      print(f"Registered container {name} with id {container.id}")
                      return
          else:
              check_id = i3.get_tree().find_by_id(id)
              if check_id is not None:
                  registry['names'][name] = id
                  registry['ids'][id] = name
                  print(f"Registered container {name} with id {id}")
              else:
                  print(f"Container with id {id} not found", file=sys.stderr)

      def get_container(name):
          """Get container ID by name from current workspace's registry."""
          registry = get_workspace_registry()
          return registry['names'].get(name)

      def split_y_axis(id):
          i3.command('[con_id="{}"] split h'.format(id))

      def split_x_axis(id):
          i3.command('[con_id="{}"] split v'.format(id))

      # Get first container id
      first_container = i3.get_tree().find_focused().id
      register_container("left_pane")

      # Make right half
      split_y_axis(first_container)
      open_terminal()
      register_container("top_right")

      # Make editor pane
      split_y_axis(get_container("left_pane"))
      set_focus(get_container("left_pane"))
      open_terminal()
      register_container("left_editor")

      # Make bottom pane
      split_x_axis(get_container("left_editor"))
      set_focus(get_container("left_editor"))
      open_terminal()
      register_container("bottom_pane")

      # Make right editor
      split_y_axis(get_container("left_editor"))
      set_focus(get_container("left_editor"))
      open_terminal()
      register_container("right_editor")

      # Split right half
      split_x_axis(get_container("top_right"))
      set_focus(get_container("top_right"))
      open_terminal()
      register_container("bottom_right")

      # Set right half width (percentage-based for 1080p)
      i3.command(f'[con_id="{get_container("bottom_right")}"] resize set width 25 ppt')

      # Set left pane width
      i3.command(f'[con_id="{get_container("left_pane")}"] resize set width 18 ppt')

      # Set left bottom pane height
      i3.command(f'[con_id="{get_container("bottom_pane")}"] resize set height 15 ppt')

      # Set editors to tabbed
      set_focus(get_container("left_editor"))
      i3.command('splitv')
      open_terminal()
      i3.command('layout tabbed')
      i3.command('mark l0')

      # Get left_editor's parent
      id = i3.get_tree().find_by_id(get_container("left_editor")).parent.id
      register_container("left_editor_parent", id)

      set_focus(get_container("right_editor"))
      i3.command('splitv')
      open_terminal()
      i3.command('layout tabbed')
      i3.command('mark r0')

      # Get right_editor's parent
      id = i3.get_tree().find_by_id(get_container("right_editor")).parent.id
      register_container("right_editor_parent", id)

      # Open vifm in left pane
      set_focus(get_container("left_pane"))
      i3.command('splitv')
      open_vifm()
      register_container("vifm")
      i3.command(f'[con_id="{get_container("left_pane")}"] kill')

      # Open lazygit in top right
      set_focus(get_container("top_right"))
      i3.command('splitv')
      open_lazygit()
      register_container("lazygit")
      i3.command(f'[con_id="{get_container("top_right")}"] kill')

      print("VIDE setup complete!")
    '')

    # Helper scripts to open files in editor panes (generated from shared template)
    (mkVideOpen { direction = "left"; mark = "l"; })
    (mkVideOpen { direction = "right"; mark = "r"; })


    # Sway-aware markdown viewer launcher
    (pkgs.writeShellScriptBin "mdview" ''
      # Sway-aware markdown viewer launcher
      # Opens markdown files in new tabs within the current container

      # Function to get current Sway container info
      get_sway_container() {
          if command -v swaymsg >/dev/null 2>&1; then
              swaymsg -t get_tree | ${pkgs.jq}/bin/jq -r '
                  def find_focused: .. | select(.focused? == true);
                  def find_parent(id): .. | select(.nodes[]?.id == id);

                  find_focused as $focused |
                  find_parent($focused.id) as $parent |
                  {
                      focused_id: $focused.id,
                      parent_id: $parent.id,
                      parent_layout: $parent.layout
                  }'
          fi
      }

      # Function to launch markdown viewer with Sway integration
      launch_viewer() {
          local file="$1"
          local container_info="$2"

          if [[ -n "$container_info" ]]; then
              local parent_id=$(echo "$container_info" | ${pkgs.jq}/bin/jq -r '.parent_id')
              local parent_layout=$(echo "$container_info" | ${pkgs.jq}/bin/jq -r '.parent_layout')

              if [[ "$parent_id" != "null" && "$parent_id" != "" ]]; then
                  swaymsg "for_window [app_id=\"markdown-viewer\"] move container to mark _mdview_target" >/dev/null 2>&1
                  swaymsg "[con_id=\"$parent_id\"] mark _mdview_target" >/dev/null 2>&1

                  if [[ "$parent_layout" != "tabbed" ]]; then
                      swaymsg "[con_id=\"$parent_id\"] layout tabbed" >/dev/null 2>&1
                  fi
              fi
          fi

          if [[ -n "$file" ]]; then
              nohup markdown-viewer "$file" >/dev/null 2>&1 &
          else
              nohup markdown-viewer >/dev/null 2>&1 &
          fi

          disown

          if [[ -n "$container_info" ]]; then
              (
                  sleep 3
                  swaymsg "unmark _mdview_target" >/dev/null 2>&1
                  swaymsg "for_window [app_id=\"markdown-viewer\"] kill" >/dev/null 2>&1
              ) &
          fi
      }

      main() {
          local file_arg=""

          if [[ $# -gt 0 ]]; then
              file_arg="$1"

              if [[ "$file_arg" != /* ]]; then
                  file_arg="$(pwd)/$file_arg"
              fi

              if [[ ! -f "$file_arg" ]]; then
                  echo "Error: File '$file_arg' not found" >&2
                  exit 1
              fi

              if [[ ! "$file_arg" =~ \.(md|markdown)$ ]]; then
                  echo "Warning: '$file_arg' doesn't appear to be a markdown file" >&2
              fi
          fi

          local container_info
          container_info=$(get_sway_container)

          if [[ -n "$container_info" && "$container_info" != "null" ]]; then
              local parent_id=$(echo "$container_info" | ${pkgs.jq}/bin/jq -r '.parent_id')
              echo "Opening markdown viewer in Sway container (parent: $parent_id)"
          else
              echo "Sway not detected or not focused, opening normally"
          fi

          launch_viewer "$file_arg" "$container_info"
          echo "Markdown viewer launched in background"
      }

      show_usage() {
          cat << EOF
      Usage: mdview [FILE]

      A Sway-aware launcher for the markdown viewer that:
      - Opens files in new tabs within the current container
      - Doesn't hijack the terminal (runs detached)
      - Handles relative and absolute file paths
      - Validates markdown file extensions

      Examples:
        mdview README.md        # Open README.md in current container
        mdview                  # Open empty viewer (use File > Open)
        mdview /path/to/doc.md  # Open absolute path

      Requirements:
      - markdown-viewer in PATH
      - swaymsg and jq for Sway integration (optional)
      EOF
      }

      case "''${1:-}" in
          -h|--help)
              show_usage
              exit 0
              ;;
          *)
              main "$@"
              ;;
      esac
    '')
  ];
}
