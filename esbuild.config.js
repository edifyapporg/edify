const path = require('path')
const esbuild = require('esbuild')
const rails = require('esbuild-rails')

const watch = process.argv.includes("--watch")

// Logs the result of each rebuild in watch mode.
const watchLogger = {
  name: "watch-logger",
  setup(build) {
    build.onEnd((result) => {
      if (result.errors.length > 0) console.error("[watch] build failed", result.errors);
      else console.log("[watch] build finished");
    });
  },
};

const options = {
  entryPoints: ["application.js"],
  bundle: true,
  outdir: path.join(process.cwd(), "app/assets/builds"),
  absWorkingDir: path.join(process.cwd(), "app/javascript"),
  plugins: watch ? [rails(), watchLogger] : [rails()],
}

if (watch) {
  esbuild.context(options).then((context) => context.watch()).catch(() => process.exit(1))
} else {
  esbuild.build(options).catch(() => process.exit(1))
}
