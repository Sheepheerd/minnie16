{
  description = "C project";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        # The Minnie16 processor module, packaged as a Ghidra extension.
        # The .sla is compiled here because Ghidra can't write it into the
        # read-only nix store at startup.
        ghidra-minnie16 = pkgs.stdenvNoCC.mkDerivation {
          pname = "ghidra-minnie16";
          version = "0.1.0";
          src = ./ghidra/Minnie16;

          buildPhase = ''
            runHook preBuild
            export HOME=$TMPDIR
            ${pkgs.ghidra}/lib/ghidra/support/sleigh \
              data/languages/minnie16.slaspec data/languages/minnie16.sla
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            dest=$out/lib/ghidra/Ghidra/Extensions/Minnie16
            mkdir -p $dest
            cp -r Module.manifest data $dest/
            # Ghidra skips extensions whose version doesn't match its own.
            cat > $dest/extension.properties <<EOF
            name=Minnie16
            description=Processor module for the Minnie16 16-bit CPU
            author=Shepard Garrett
            createdOn=
            version=${pkgs.ghidra.version}
            EOF
            # Keep Ghidra from trying to create a lock file in the store.
            touch $dest/.dbDirLock
            runHook postInstall
          '';
        };

        # Ghidra with the Minnie16 module already installed. This is the
        # source build, not ghidra-bin: ghidra-bin has no decompiler for
        # aarch64 Linux.
        ghidra = pkgs.ghidra.withExtensions (_: [ ghidra-minnie16 ]);
      in
      {
        packages.ghidra = ghidra;
        packages.ghidra-minnie16 = ghidra-minnie16;

        apps.ghidra = {
          type = "app";
          program = "${ghidra}/bin/ghidra";
        };

        packages.default = pkgs.stdenv.mkDerivation {
          pname = "minnie16";
          version = "0.1.0";
          src = ./.;

          nativeBuildInputs = [
            pkgs.cmake
            pkgs.pkg-config
          ];
          buildInputs = [ pkgs.SDL2 ];

        };

        devShells.default =
          let
            masm = pkgs.writeShellScriptBin "masm" ''
              exec ${pkgs.python3}/bin/python3 "${self}/tools/m16asm.py" "$@"

            '';

          in
          pkgs.mkShell {
            packages = [ ghidra ] ++ (with pkgs; [
              gcc
              gdb
              cmake
              gnumake
              pkg-config
              clang-tools
              masm
              python3
              SDL2
              emscripten
              nodejs
              # valgrind
            ]);
          };
      }
    );
}
