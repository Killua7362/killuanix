{
  imports = [
    ./opencode.nix
    ./claude.nix
    ./cc-hooks-ts.nix
    ./pkexec-broker
    # ./rtk.nix  # disabled 2026-12-19 — rtk PreToolUse hook off; Claude uses plain commands
    # ./claudio.nix  # disabled — no contextual hook sounds
    ./claude-resources
    ./claude-kit
    ./claude-launchers
    ./ruflo-cli.nix
    ./claude-flow-cli.nix
    ./ccr.nix
    ./ccmanager.nix
    ./claude-statusline
    ./jupyter-env-mcp.nix
    ./kindly-web-search.nix
    ./libreoffice-mcp-launcher.nix
    ./oracle-sqlcl-mcp.nix
    ./postgres-mcp.nix
    ./gitlab-mcp.nix
    ./serena-mcp.nix
    ./codebase-memory-mcp.nix
    ./claude-history.nix
    ./freshrss-mcp
    ./fileshare-mcp
    ./den
  ];
}
