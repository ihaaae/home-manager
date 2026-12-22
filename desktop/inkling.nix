{ config, ... }:
let
  runtime = "${config.xdg.dataHome}/inkling";
  weights = "/mnt/data/models/thinkingmachines/Inkling-2-Mini/model-00001-of-00001.safetensors";
  model = "inkling-2-mini";
  context = 32768;
  host = "127.0.0.1";
  port = "8095";
in {
  xdg.configFile."inkling/config.json".text = builtins.toJSON {
    model_name = model;
    arch = "inkling2_loop";
    backend = "cuda";
    cwd = runtime;
    exe = "engine/strata-inkling";
    tokenizer = "${runtime}/tokenizer";
    args = [
      "--native" weights "--max-context" (toString context) "--parallel" "1"
      "--kv" "fp16" "--draft" "off" "--cpu-threads" "8" "--vram-reserve-mib" "2048"
    ];
  };

  systemd.user.services.inkling = {
    Unit = {
      Description = "Inkling 2 Mini local inference (Strata)";
      ConditionPathIsMountPoint = "/mnt/data";
      ConditionPathExists = weights;
      ConditionFileIsExecutable = "${runtime}/engine/strata-inkling";
    };
    Service = {
      WorkingDirectory = runtime;
      Environment = "LD_LIBRARY_PATH=${runtime}/engine";
      ExecStart = "${runtime}/app/python/bin/python3 ${runtime}/app/serve/server.py"
        + " --engine strata --config ${config.xdg.configHome}/inkling/config.json"
        + " --host ${host} --port ${port} --offline --lazy --idle-unload 600";
      NoNewPrivileges = true;
    };
    Install.WantedBy = [ "default.target" ];
  };

  home.file.".pi/agent/models.json".text = builtins.toJSON {
    providers.strata = {
      baseUrl = "http://${host}:${port}/v1";
      api = "openai-completions";
      apiKey = "local"; # Pi requires a placeholder for unauthenticated endpoints.
      models = [ {
        id = model;
        contextWindow = context;
        maxTokens = 8192;
        input = [ "text" ];
      } ];
    };
  };
}
