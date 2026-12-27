{
  description = "Maple Mono built from this fork's frozen configuration";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" ];
      forEachSystem = nixpkgs.lib.genAttrs systems;

      perSystem = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};

          # Build dependencies pinned by uv.lock in pyproject.toml: keep them in
          # sync with the `dependencies` table, not with the dev group.
          python = pkgs.python3.withPackages (ps: with ps; [
            brotli
            fontmake
            fonttools
            glyphslib
            py7zr
            skia-pathops
            ttfautohint-py
          ]);

          # Upstream replaces this release asset in place. Keep the fetchzip
          # hash and the pipeline's extracted-directory digest in sync.
          # This snapshot matches upstream 3d0dfd06 (WenYuan 1.110).
          cjkStaticBase = pkgs.fetchzip {
            url = "https://github.com/subframe7536/maple-font/releases/download/cjk-base/cn-base-static.zip";
            stripRoot = false;
            hash = "sha256-+fDv9KLLjTlnytfsd9BQie8h0MDSCIW80c88aU6QD/E=";
          };
          cjkStaticBaseDigest = "1a5510c42179d82c8643ee8d481b329fdd3f2e57719b22852e2d5f525c4154f0";

          mapleMono = pkgs.stdenv.mkDerivation {
            pname = "maple-mono-custom";
            version = "8.0b3";

            src = ./.;

            nativeBuildInputs = [ python ];

            # Static hinted styles only: TTF-AutoHint is the hinted base used by
            # NF/NF-CN, so the unhinted TTF, OTF, WOFF2 and variable outputs are
            # skipped to keep the closure small.
            env = {
              SOURCE_DATE_EPOCH = "315532800";
              HOME = "/homeless-shelter";
            };

            postPatch = ''
              rm -rf sources/cjk/cn/static
              cp -r ${cjkStaticBase} sources/cjk/cn/static
              chmod -R u+w sources/cjk/cn/static
              printf '%s\n' ${cjkStaticBaseDigest} > sources/cjk/cn/static-cn.sha256
            '';

            buildPhase = ''
              runHook preBuild
              python build.py --format ttf
              runHook postBuild
            '';

            installPhase = ''
              runHook preInstall
              mkdir -p $out/share/fonts/{maple-mono,maple-mono-nerd-font,maple-mono-nerd-font-cn}
              cp fonts/TTF-AutoHint/*.ttf $out/share/fonts/maple-mono/
              cp fonts/NF/*.ttf $out/share/fonts/maple-mono-nerd-font/
              cp fonts/NF-CN/*.ttf $out/share/fonts/maple-mono-nerd-font-cn/
              runHook postInstall
            '';

            meta = with pkgs.lib; {
              description = "Maple Mono built with this repository's frozen config";
              homepage = "https://github.com/subframe7536/maple-font";
              license = licenses.ofl;
              platforms = platforms.unix;
            };
          };
        in
        {
          packages = {
            default = mapleMono;
            maple-mono-custom = mapleMono;
          };

          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              python3
              uv
              git
              fontforge
            ];
            env.UV_PYTHON_DOWNLOADS = "never";
          };
        };
    in
    {
      packages = forEachSystem (system: (perSystem system).packages);
      devShells = forEachSystem (system: (perSystem system).devShells);
    };
}