{
  codex = {
    version = "0.177.3";
    override = finalAttrs: old: {
      buildCommit = "58a34cdec07973026e933ce8ee6d436df11d22b9";
      src = old.src.override {
        rev = finalAttrs.buildCommit;
        hash = "sha256-+F6+o65JDjYEDPFZ0GNbDdnQuarpK1mVULhpjVS+3P0=";
      };
      cargoHash = "sha256-VhI0Y14sF+WoMW8TF6tJe1/Km1qcJ0P582tU1Z3zsqs=";
    };
  };
}
