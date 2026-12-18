{...}: {
  virtualisation.quadlet.containers.boeing-mongo-express = {
    autoStart = false;

    containerConfig = {
      # 1.0.2 is the newest release; the -20-alpine3.19 variant is the newest
      # rebuild of it (Node 20, Nov 2024) vs the plain tag (May 2024).
      image = "docker.io/library/mongo-express:1.0.2-20-alpine3.19";
      publishPorts = ["8181:8081"];
      environments = {
        ME_CONFIG_MONGODB_ADMINUSERNAME = "root";
        ME_CONFIG_MONGODB_ADMINPASSWORD = "root";
        # mongo-express resolves "boeing-mongo" via podman's built-in DNS on
        # the default network — both containers share the rootful podman
        # network, so the hostname matches the quadlet name.
        ME_CONFIG_MONGODB_URL = "mongodb://root:root@boeing-mongo:27017/?authSource=admin";
        ME_CONFIG_BASICAUTH_USERNAME = "admin";
        ME_CONFIG_BASICAUTH_PASSWORD = "admin";
      };
      labels = ["io.containers.autoupdate=registry"];
    };

    serviceConfig = {
      Restart = "always";
      TimeoutStartSec = 300;
    };

    unitConfig = {
      Description = "Boeing - mongo-express UI for boeing-mongo";
      After = ["network-online.target" "podman.socket" "boeing-mongo.service"];
      Requires = ["podman.socket" "boeing-mongo.service"];
    };
  };
}
