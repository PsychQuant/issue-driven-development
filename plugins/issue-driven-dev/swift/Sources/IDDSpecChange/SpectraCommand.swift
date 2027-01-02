import IDDSystem
import IDDText

#if canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#else
import Glibc
#endif

/// Spectra's command: `spectra` or `spxa` (#742)
enum SpectraCommand {
    case found(Str)
    /// There is none to call. `install` is "npm" when the npm package can be installed here, else "".
    case missing(install: Str, message: Str)

    static let npmInstall: Str = "npm install -g @kaochenlong/spxa@latest"  // the contract's install block runs this (#742)
    static let licence: Str = "https://github.com/kaochenlong/spectra-app/blob/main/npm/spxa/native/LICENSE"
    static let notOptional: Str = "; the spec change is not optional in a repository you can write to"
    static let desktopHint: Str = "; on macOS the desktop app is the other way: `brew install --cask spectra-app` "
        + "(https://github.com/kaochenlong/spectra-app), then link its command onto PATH"
    /// #747: IDD never does it for anybody
    static let cloudHint: Str = ". This is a Claude Code cloud session, and an install made in it is gone with it. If you "
        + "accept the licence for your own cloud sessions, put that command into the setup script of your cloud "
        + "environment (section \"Spectra's command\" of references/claude-code-remote-tools.md in the plugin)"
    static let leastNode = [22, 14]
    static let applications: Str = "/Applications"

    /// The path of the command, for a caller that does not say why there is none
    static func path() throws -> Str {
        guard let path = Command.locate("spectra") ?? Command.locate("spxa") else {
            throw Fail("Spectra's command (spectra or spxa) is not on PATH")
        }
        return path
    }

    /// <system>-<processor> of this machine, in the names of the npm package's builds
    static func platform() -> Str {
        #if os(macOS)
        let system = "darwin"
        #else
        let system = "linux"
        #endif
        var names = utsname()
        uname(&names)
        let machine = withUnsafeBytes(of: &names.machine) { Str(replacing: Array($0.prefix { $0 != 0 })) }.lower()
        let processors: [Str: Str] = ["x86_64": "x64", "amd64": "x64", "arm64": "arm64", "aarch64": "arm64"]
        return "\(system)-\(processors[machine] ?? (machine.isEmpty ? "unknown" : machine))"
    }

    private enum Node {
        case missing
        case withoutVersion
        case version([Str])
    }

    private static func node() throws -> Node {
        guard let path = Command.locate("node") else { return .missing }
        guard let result = try? Command([path, "--version"], limit: 20).run(), let output = try? Str(utf8: result.output),
            result.code == 0, let match = try Patterns.nodeVersion.fullMatch(output)
        else { return .withoutVersion }
        return .version((1...3).map { match[$0].decimalNumber() })
    }

    /// The command to call. The causes are checked in the order of requirement "A missing Spectra command names its
    /// cause".
    static func choose(platform: Str, applications: Str) throws -> SpectraCommand {
        func missing(_ message: Str, install: Str = "") -> SpectraCommand {
            .missing(install: install, message: message + notOptional)
        }
        let (system, _, processor) = platform.partition("-")
        let app = Paths.join(applications, "Spectra.app")
        if Command.locate("spectra") != nil { return .found("spectra") }
        if system == "darwin", Files.isDirectory(app) {
            let command = Paths.join(app, "Contents", "MacOS", "spectra").quotedForShell
            return missing(
                "install Spectra's command: the desktop app is installed but `spectra` is not on PATH. Link its command "
                    + "into a directory on PATH (`ln -s \(command) <directory on PATH>/spectra`) and run the wrapper again")
        }
        if Command.locate("spxa") != nil { return .found("spxa") }
        let desktop = system == "darwin" ? desktopHint : ""
        if system == "windows" {
            return missing(
                "install Spectra: IDD does not install it on Windows yet (#745); install it yourself (`\(npmInstall)`) and "
                    + "run the wrapper again")
        }
        if (system != "darwin" && system != "linux") || (processor != "x64" && processor != "arm64") {
            return missing(
                "install Spectra: its npm package has no build for this platform (\(platform)), so IDD cannot install it "
                    + "here")
        }
        let need: Str = "install Spectra: IDD installs its command `spxa` with npm, which needs Node.js 22.14 or newer"
        switch try node() {
        case .missing:
            return missing("\(need), and `node` is not on PATH. Install Node.js and run the wrapper again" + desktop)
        case .withoutVersion:
            return missing(
                "\(need), and `node --version` did not print a version. Fix Node.js and run the wrapper again" + desktop)
        case .version(let numbers) where !Version.isAtLeast(numbers, leastNode):
            return missing(
                "\(need); this Node.js is \(numbers.joined(".")). Update Node.js and run the wrapper again" + desktop)
        case .version: break
        }
        if Command.locate("npm") == nil {
            return missing("\(need), and `npm` is not on PATH. Install npm and run the wrapper again" + desktop)
        }
        return missing(
            "install Spectra: its command is not on PATH. In an attended run IDD asks once and then runs `\(npmInstall)`; "
                + "installing it accepts Spectra's licence (\(licence)). An unattended run does not install it: run that "
                + "command yourself and run the wrapper again" + desktop + (CloudSession.isCurrent ? cloudHint : ""),
            install: "npm")
    }

    /// The first skill whose text `<command> instructions --skill <name>` does not print (#648). The names are Spectra's
    /// own, without the prefix `spectra-`.
    static func unprintableSkill(_ command: Str) throws -> Str? {
        try (["propose", "apply", "verify"] as [Str]).first { name in
            do {
                guard let path = Command.locate(command) else { return true }
                let result = try Command([path, "instructions", "--skill", name], limit: 60).run()
                return result.code != 0 || result.output.isBlank
            } catch is SystemFailure {
                return true
            } catch is TimeoutFailure {
                return true
            }
        }
    }
}

extension SpecChange {
    static func preflight(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(
            arguments, allowed: ["--cwd", "--can-write", "--platform", "--appdir"], required: ["--cwd", "--can-write"])
        guard options["--can-write"] == "yes" || options["--can-write"] == "no" else {
            throw Usage("--can-write must be yes or no")
        }
        func answer(_ status: Str, _ message: Str, _ code: Int32) throws -> Int32 {
            try emit(["status": .string(status), "message": .string(message)], code)
        }
        do {
            let top = try Git.top(of: options["--cwd"])
            if options["--can-write"] == "no" {
                return try answer(
                    "third-party",
                    "the account cannot write to this repository: implement without a spec change and declare "
                        + "`**Spec**: third-party clone`", 0)
            }
            if try Configuration.declinesSpecs(top) {
                return try answer(
                    "declined",
                    "the owner of this repository keeps no specs (`spec` in the IDD configuration): implement without a "
                        + "spec change and declare `**Spec**: \(Declaration.declined)`", 0)
            }
            if try Git.isLinkedWorktree(top) {
                return try answer(
                    "linked-worktree",
                    "this is a git linked worktree; spectra writes into the main working tree from here. Run in the main "
                        + "tree or a standalone clone", 1)
            }
            let command: Str
            switch try SpectraCommand.choose(
                platform: options.optional("--platform") ?? SpectraCommand.platform(),
                applications: options.optional("--appdir") ?? SpectraCommand.applications)
            {
            case .found(let name): command = name
            case .missing(let install, let message):
                return try emit(
                    ["install": .string(install), "message": .string(message), "status": "install-spectra"], 1)
            }
            if let skill = try SpectraCommand.unprintableSkill(command) {
                return try emit(
                    [
                        "status": "install-spectra", "install": "",
                        "message": .string(
                            "update Spectra: `\(command) instructions --skill \(skill)` prints no text, and the wrapper "
                                + "follows that text when the session does not list Spectra's skills. Update it (the "
                                + "desktop app, or `\(SpectraCommand.npmInstall)`) and run the wrapper again"
                                + SpectraCommand.notOptional),
                    ], 1)
            }
            let specs = try SpecDirectory.inWorkingTree(top)
            if !Files.isDirectory(Paths.join(top, specs)) {
                return try answer(
                    "init-openspec",
                    "this repository has no \(specs)/ directory. An issue that changes behaviour needs one: the wrapper "
                        + "makes it and commits it with `spec-change.py init` (`\(command) init` at its top level)", 1)
            }
            if try Bootstrap.isUncommitted(top, specs) {
                return try answer(
                    "init-openspec",
                    "\(specs)/ is there, but no commit holds it: the wrapper commits it with `spec-change.py init`", 1)
            }
            return try answer("ready", "", 0)
        } catch let fail as Fail {
            return try answer("error", fail.message, 2)
        }
    }
}
