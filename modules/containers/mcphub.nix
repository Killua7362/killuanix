# MCP Hub — NixOS stub, not imported by default.
# To enable: add `./mcphub.nix` to imports in ./default.nix
{pkgs, ...}: let
  mcp-dockerfile = pkgs.writeText "Dockerfile" ''
    # syntax=docker/dockerfile:1

    # Build stage
    FROM node:26-alpine AS build
    WORKDIR /app
    RUN apk add --no-cache python3 make g++
    COPY package*.json ./
    RUN npm ci
    COPY . ./
    RUN npm run build

    # Runtime stage
    FROM node:26-alpine
    WORKDIR /app
    COPY --from=build /app/dist ./dist
    COPY --from=build /app/package*.json ./
    RUN npm ci --omit=dev
    RUN apk add --no-cache docker-cli

    EXPOSE 31415

    ENTRYPOINT ["node", "dist/cli.js"]
    CMD ["--port", "31415", "--config", "/config/mcp-servers.json"]
  '';

  dockerignore = pkgs.writeText ".dockerignore" ''
    node_modules
    npm-debug.log
    tests
    .vscode
    .git
    .gitignore
    *.md
    *.log
    examples
    *.local
    *.env
    *.DS_Store
  '';

  mcp-server-src = pkgs.fetchFromGitHub {
    owner = "ravitemer";
    repo = "mcp-hub";
    rev = "9d757d6c80942f27c7912e8e7cbf7f93e67c2b16"; # v5.1.0 (2026-12-18); needs node >= 22
    hash = "sha256-p1czTUh8CXiuG1VjwFUZRUAjS6E/YeWnpYc+EesARkY=";
  };

  buildContext = pkgs.runCommand "mcp-server-context" {} ''
    cp -r ${mcp-server-src} $out
    chmod -R u+w $out
    cp ${dockerignore} $out/.dockerignore
  '';
in {
  environment.etc."mcp-server/mcp-servers.json".text = builtins.toJSON {
    servers = [];
  };

  virtualisation.quadlet = {
    builds.mcp-server = {
      buildConfig = {
        tag = "localhost/mcp-server:latest";
        file = "${mcp-dockerfile}";
        workdir = "${buildContext}";
        pull = "missing";
      };

      serviceConfig.TimeoutStartSec = 900;
      unitConfig.Description = "Build MCP Server OCI image";
    };

    containers.mcp-server = {
      autoStart = false;

      containerConfig = {
        image = "localhost/mcp-server:latest";

        publishPorts = [
          "31415:31415"
        ];

        volumes = [
          "/etc/mcp-server/mcp-servers.json:/config/mcp-servers.json:ro,z"
          "/var/run/docker.sock:/var/run/docker.sock:z"
        ];

        networks = ["portainer-net"];

        securityLabelDisable = true;
      };

      serviceConfig = {
        Restart = "always";
        TimeoutStartSec = 600;
      };

      unitConfig = {
        Description = "MCP Server - Model Context Protocol";
        After = [
          "network-online.target"
          "podman.socket"
          "mcp-server-build.service"
        ];
        Requires = [
          "podman.socket"
          "mcp-server-build.service"
        ];
      };
    };
  };
}
