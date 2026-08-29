import * as fs from "node:fs/promises"
import * as os from "node:os"
import * as path from "node:path"
import { z } from "zod"
import type { CmuxContext, CmuxEnvironment, OpencodeClient, ResolveExecutable } from "../kdco-primitives"
import {
	canUseCmuxWorkflow,
	detectCmuxContext,
	escapeAppleScript,
	escapeBash,
	escapeBatch,
	getTempDir,
	isInsideTmux,
	logWarn,
	Mutex,
	TimeoutError,
	withTimeout,
} from "../kdco-primitives"

export {
	canUseCmuxWorkflow,
	detectCmuxContext,
	type CmuxContext,
	type CmuxEnvironment,
	type ResolveExecutable,
} from "../kdco-primitives"

export async function withTempScript<T>(
	scriptContent: string,
	fn: (scriptPath: string) => Promise<T>,
	extension: string = ".sh",
	client?: OpencodeClient,
): Promise<T> {
	const scriptPath = path.join(
		getTempDir(),
		`worktree-${Date.now()}-${Math.random().toString(36).slice(2)}${extension}`,
	)
	await Bun.write(scriptPath, scriptContent)
	await fs.chmod(scriptPath, 0o755)

	try {
		return await fn(scriptPath)
	} finally {
		try {
			if (await Bun.file(scriptPath).exists()) {
				await fs.rm(scriptPath)
			}
		} catch (cleanupError) {
			logWarn(client, "worktree", `Failed to cleanup temp script: ${scriptPath}: ${cleanupError}`)
		}
	}
}

function wrapWithSelfCleanup(script: string): string {
	return `#!/bin/bash
trap 'rm -f "$0"' EXIT INT TERM
${script}`
}

function wrapBatchWithSelfCleanup(script: string): string {
	return `@echo off
${script}
(goto) 2>nul & del "%~f0"`
}

function buildWarpLaunchConfigYaml(
	name: string,
	cwd: string,
	configPath: string,
	command?: string,
): string {
	const quotedName = JSON.stringify(name)
	const quotedCwd = JSON.stringify(cwd)
	const cleanupCommand = `rm -f "${escapeBash(configPath)}"`
	const commands = [cleanupCommand]
	if (command) {
		commands.push(command)
	}
	const commandsBlock = `\n          commands:${commands
		.map((cmd) => `\n            - exec: ${JSON.stringify(cmd)}`)
		.join("")}`

	return `---
name: ${quotedName}
active_window_index: 0
windows:
  - active_tab_index: 0
    tabs:
      - layout:
          cwd: ${quotedCwd}${commandsBlock}
`
}

function getWarpLaunchConfigDir(): string {
	const xdgDataHome = process.env.XDG_DATA_HOME ?? path.join(os.homedir(), ".local", "share")
	return path.join(xdgDataHome, "warp-terminal", "launch_configurations")
}

export type TerminalType = "tmux" | "cmux" | "macos" | "windows" | "linux-desktop"

export interface TerminalResult {
	success: boolean
	error?: string
}

function normalizeArgv(argv?: string[]): string[] {
	if (!argv) {
		return []
	}
	return argv
}

export function buildBashCommandFromArgv(argv?: string[]): string | undefined {
	const normalizedArgv = normalizeArgv(argv)
	if (normalizedArgv.length === 0) {
		return undefined
	}
	return normalizedArgv.map((arg) => `"${escapeBash(arg)}"`).join(" ")
}

export function buildBatchCommandFromArgv(argv?: string[]): string | undefined {
	const normalizedArgv = normalizeArgv(argv)
	if (normalizedArgv.length === 0) {
		return undefined
	}
	return normalizedArgv.map((arg) => `"${escapeBatch(arg).replace(/"/g, '""')}"`).join(" ")
}

type CmuxCommandResult = {
	exitCode: number
	stderr: string
}
type RunCmuxCommand = (args: string[]) => CmuxCommandResult | Promise<CmuxCommandResult>

export interface CmuxTerminalExecutionResult {
	terminalResult: TerminalResult
	hasStateMutation: boolean
}

const CMUX_COMMAND_TIMEOUT_MS = 1500

const tmuxMutex = new Mutex()

const STABILIZATION_DELAY_MS = 150

const wslEnvSchema = z.object({
	WSL_DISTRO_NAME: z.string().optional(),
	WSLENV: z.string().optional(),
})

const linuxTerminalEnvSchema = z.object({
	KITTY_WINDOW_ID: z.string().optional(),
	WEZTERM_PANE: z.string().optional(),
	ALACRITTY_WINDOW_ID: z.string().optional(),
	GHOSTTY_RESOURCES_DIR: z.string().optional(),
	TERM_PROGRAM: z.string().optional(),
	GNOME_TERMINAL_SERVICE: z.string().optional(),
	KONSOLE_VERSION: z.string().optional(),
})

const macTerminalEnvSchema = z.object({
	TERM_PROGRAM: z.string().optional(),
	GHOSTTY_RESOURCES_DIR: z.string().optional(),
	ITERM_SESSION_ID: z.string().optional(),
	KITTY_WINDOW_ID: z.string().optional(),
	ALACRITTY_WINDOW_ID: z.string().optional(),
	__CFBundleIdentifier: z.string().optional(),
})

type LinuxTerminal =
	| "kitty"
	| "wezterm"
	| "alacritty"
	| "ghostty"
	| "warp"
	| "foot"
	| "gnome-terminal"
	| "konsole"
	| "yakuake"
	| "xfce4-terminal"
	| "xdg-terminal-exec"
	| "x-terminal-emulator"
	| "xterm"

type MacTerminal = "ghostty" | "iterm" | "warp" | "kitty" | "alacritty" | "terminal"

function isInsideWSL(): boolean {
	const parsed = wslEnvSchema.safeParse(process.env)
	if (parsed.success && (parsed.data.WSL_DISTRO_NAME || parsed.data.WSLENV)) {
		return true
	}

	try {
		return os.release().toLowerCase().includes("microsoft")
	} catch {
		return false
	}
}

type PlatformTerminalType = Exclude<TerminalType, "tmux" | "cmux">

function detectPlatformTerminalType(): PlatformTerminalType {
	if (process.platform === "linux" && isInsideWSL()) {
		return "windows"
	}

	switch (process.platform) {
		case "darwin":
			return "macos"
		case "win32":
			return "windows"
		case "linux":
			return "linux-desktop"
		default:
			return "linux-desktop"
	}
}

export function detectTerminalType(): TerminalType {
	if (isInsideTmux()) {
		return "tmux"
	}

	if (canUseCmuxWorkflow()) {
		return "cmux"
	}

	return detectPlatformTerminalType()
}

export async function openTmuxWindow(options: {
	sessionName?: string
	windowName: string
	cwd: string
	argv?: string[]
}): Promise<TerminalResult> {
	const { sessionName, windowName, cwd, argv } = options
	const command = buildBashCommandFromArgv(argv)

	return tmuxMutex.runExclusive(async () => {
		try {
			const tmuxArgs = ["new-window", "-n", windowName, "-c", cwd, "-P", "-F", "#{pane_id}"]

			if (sessionName) {
				tmuxArgs.splice(1, 0, "-t", sessionName)
			}

			if (command) {
				const scriptPath = path.join(getTempDir(), `worktree-${Bun.randomUUIDv7()}.sh`)
				const escapedCwd = escapeBash(cwd)
				const scriptContent = wrapWithSelfCleanup(
					`cd "${escapedCwd}" || exit 1
${command}
exec $SHELL`,
				)
				await Bun.write(scriptPath, scriptContent)
				Bun.spawnSync(["chmod", "+x", scriptPath])

				tmuxArgs.push("--", "bash", scriptPath)
			}

			const createResult = Bun.spawnSync(["tmux", ...tmuxArgs])

			if (createResult.exitCode !== 0) {
				return {
					success: false,
					error: `Failed to create tmux window: ${createResult.stderr.toString()}`,
				}
			}

			await Bun.sleep(STABILIZATION_DELAY_MS)

			return { success: true }
		} catch (error) {
			return {
				success: false,
				error: error instanceof Error ? error.message : String(error),
			}
		}
	})
}

export function buildCmuxCommandSequence(
	_context: CmuxContext,
	cwd: string,
	argv?: string[],
): string[][] {
	const cmuxArgs = ["new-workspace", "--cwd", cwd]
	const command = buildBashCommandFromArgv(argv)

	if (command) {
		cmuxArgs.push("--command", command)
	}

	return [cmuxArgs]
}

async function runCmuxCommandWithBun(
	cmuxCommand: string,
	args: string[],
): Promise<CmuxCommandResult> {
	const proc = Bun.spawn([cmuxCommand, ...args], {
		stdout: "ignore",
		stderr: "pipe",
	})

	try {
		const exitCode = await withTimeout(
			proc.exited,
			CMUX_COMMAND_TIMEOUT_MS,
			`cmux ${args[0]} timed out after ${CMUX_COMMAND_TIMEOUT_MS}ms`,
		)
		const stderr = await new Response(proc.stderr).text()
		return {
			exitCode,
			stderr: stderr.trim(),
		}
	} catch (error) {
		if (error instanceof TimeoutError) {
			try {
				proc.kill()
			} catch {
				// Best-effort process cleanup
			}
		}

		throw error
	}
}

export async function openCmuxTerminalWithState(
	cwd: string,
	argv?: string[],
	options?: {
		env?: CmuxEnvironment
		resolveExecutable?: ResolveExecutable
		runCmuxCommand?: RunCmuxCommand
		cmuxCommand?: string
	},
): Promise<CmuxTerminalExecutionResult> {
	if (!cwd) {
		return {
			terminalResult: { success: false, error: "Working directory is required" },
			hasStateMutation: false,
		}
	}

	const env = options?.env ?? process.env
	const cmuxCommand = options?.cmuxCommand ?? "cmux"
	const resolveExecutable = options?.resolveExecutable ?? ((executable) => Bun.which(executable))
	if (!canUseCmuxWorkflow(env, resolveExecutable, cmuxCommand)) {
		return {
			terminalResult: { success: false, error: "cmux environment not available" },
			hasStateMutation: false,
		}
	}

	const context = detectCmuxContext(env)
	const runCmuxCommand: RunCmuxCommand =
		options?.runCmuxCommand ?? ((args) => runCmuxCommandWithBun(cmuxCommand, args))
	const commandSequence = buildCmuxCommandSequence(context, cwd, argv)
	let hasStateMutation = false

	for (const args of commandSequence) {
		let result: CmuxCommandResult
		try {
			result = await runCmuxCommand(args)
		} catch (error) {
			const hasIndeterminateMutation = error instanceof TimeoutError
			return {
				terminalResult: {
					success: false,
					error: `cmux ${args[0]} failed: ${error instanceof Error ? error.message : String(error)}`,
				},
				hasStateMutation: hasStateMutation || hasIndeterminateMutation,
			}
		}

		if (result.exitCode !== 0) {
			const stderr = result.stderr || "unknown cmux error"
			return {
				terminalResult: {
					success: false,
					error: `cmux ${args[0]} failed: ${stderr}`,
				},
				hasStateMutation,
			}
		}

		hasStateMutation = true
	}

	return { terminalResult: { success: true }, hasStateMutation }
}

export async function openCmuxTerminal(
	cwd: string,
	argv?: string[],
	options?: {
		env?: CmuxEnvironment
		resolveExecutable?: ResolveExecutable
		runCmuxCommand?: RunCmuxCommand
		cmuxCommand?: string
	},
): Promise<TerminalResult> {
	const result = await openCmuxTerminalWithState(cwd, argv, options)
	return result.terminalResult
}

function detectCurrentMacTerminal(): MacTerminal {
	const env = macTerminalEnvSchema.parse(process.env)

	if (env.GHOSTTY_RESOURCES_DIR) return "ghostty"
	if (env.ITERM_SESSION_ID) return "iterm"
	if (env.KITTY_WINDOW_ID) return "kitty"
	if (env.ALACRITTY_WINDOW_ID) return "alacritty"
	if (env.__CFBundleIdentifier === "dev.warp.Warp-Stable") return "warp"

	const termProgram = env.TERM_PROGRAM?.toLowerCase()
	switch (termProgram) {
		case "ghostty":
			return "ghostty"
		case "iterm.app":
			return "iterm"
		case "warpterm":
			return "warp"
		case "apple_terminal":
			return "terminal"
	}

	return "terminal"
}

export async function openMacOSTerminal(cwd: string, argv?: string[]): Promise<TerminalResult> {
	if (!cwd) {
		return { success: false, error: "Working directory is required" }
	}

	const escapedCwd = escapeBash(cwd)
	const command = buildBashCommandFromArgv(argv)
	const scriptContent = wrapWithSelfCleanup(
		command ? `cd "${escapedCwd}" && ${command}\nexec bash` : `cd "${escapedCwd}"\nexec bash`,
	)

	const terminal = detectCurrentMacTerminal()

	let detachedScriptPath: string | null = null

	try {
		switch (terminal) {
			case "ghostty": {
				try {
					const proc = Bun.spawn(
						[
							"open",
							"-na",
							"Ghostty.app",
							"--args",
							`--working-directory=${cwd}`,
							"-e",
							"bash",
							"-c",
							command ? `cd "${escapedCwd}" && ${command}` : `cd "${escapedCwd}"`,
						],
						{
							detached: true,
							stdio: ["ignore", "ignore", "ignore"],
						},
					)
					proc.unref()
					return { success: true }
				} catch (error) {
					return {
						success: false,
						error: error instanceof Error ? error.message : String(error),
					}
				}
			}

			case "kitty": {
				const remoteResult = await withTempScript(scriptContent, async (scriptPath) => {
					const result = Bun.spawnSync([
						"kitty",
						"@",
						"launch",
						"--type",
						"tab",
						"--cwd",
						cwd,
						"--",
						"bash",
						scriptPath,
					])
					return result.exitCode === 0
				})
				if (remoteResult) {
					return { success: true }
				}

				detachedScriptPath = path.join(
					getTempDir(),
					`worktree-${Date.now()}-${Math.random().toString(36).slice(2)}.sh`,
				)
				await Bun.write(detachedScriptPath, scriptContent)
				await fs.chmod(detachedScriptPath, 0o755)

				const kittyProc = Bun.spawn(
					["kitty", "--directory", cwd, "-e", "bash", detachedScriptPath],
					{
						detached: true,
						stdio: ["ignore", "ignore", "ignore"],
					},
				)
				kittyProc.unref()
				detachedScriptPath = null
				return { success: true }
			}

			case "alacritty": {
				detachedScriptPath = path.join(
					getTempDir(),
					`worktree-${Date.now()}-${Math.random().toString(36).slice(2)}.sh`,
				)
				await Bun.write(detachedScriptPath, scriptContent)
				await fs.chmod(detachedScriptPath, 0o755)

				const alacrittyProc = Bun.spawn(
					["alacritty", "--working-directory", cwd, "-e", "bash", detachedScriptPath],
					{
						detached: true,
						stdio: ["ignore", "ignore", "ignore"],
					},
				)
				alacrittyProc.unref()
				detachedScriptPath = null
				return { success: true }
			}

			case "warp": {
				detachedScriptPath = path.join(
					getTempDir(),
					`worktree-${Date.now()}-${Math.random().toString(36).slice(2)}.sh`,
				)
				await Bun.write(detachedScriptPath, scriptContent)
				await fs.chmod(detachedScriptPath, 0o755)

				const warpProc = Bun.spawn(["open", "-b", "dev.warp.Warp-Stable", detachedScriptPath], {
					detached: true,
					stdio: ["ignore", "ignore", "ignore"],
				})
				warpProc.unref()
				detachedScriptPath = null
				return { success: true }
			}

			case "iterm": {
				detachedScriptPath = path.join(
					getTempDir(),
					`worktree-${Date.now()}-${Math.random().toString(36).slice(2)}.sh`,
				)
				await Bun.write(detachedScriptPath, scriptContent)
				await fs.chmod(detachedScriptPath, 0o755)

				const escapedPath = escapeAppleScript(detachedScriptPath)
				const appleScript = `
				tell application "iTerm"
					if not (exists window 1) then
						reopen
					else
						tell current window
							create tab with default profile
						end tell
					end if
					activate
					tell first session of current tab of current window
						write text "${escapedPath}"
					end tell
				end tell
			`
				const result = Bun.spawnSync(["osascript", "-e", appleScript])
				if (result.exitCode !== 0) {
					try {
						await fs.rm(detachedScriptPath)
					} catch {
						// Best-effort cleanup
					}
					return {
						success: false,
						error: `iTerm AppleScript failed: ${result.stderr.toString()}`,
					}
				}
				detachedScriptPath = null
				return { success: true }
			}

			default: {
				return await withTempScript(scriptContent, async (scriptPath) => {
					const proc = Bun.spawn(["open", "-a", "Terminal", scriptPath], {
						stdio: ["ignore", "ignore", "pipe"],
					})
					const exitCode = await proc.exited
					if (exitCode !== 0) {
						const stderr = await new Response(proc.stderr).text()
						return { success: false, error: `Failed to open Terminal: ${stderr}` }
					}
					return { success: true }
				})
			}
		}
	} catch (error) {
		if (detachedScriptPath) {
			try {
				await fs.rm(detachedScriptPath)
			} catch {
				// Best-effort cleanup
			}
		}
		return {
			success: false,
			error: `Failed to open terminal: ${error instanceof Error ? error.message : String(error)}`,
		}
	}
}

function detectCurrentLinuxTerminal(): LinuxTerminal | null {
	const env = linuxTerminalEnvSchema.parse(process.env)

	const termProgram = env.TERM_PROGRAM?.toLowerCase()

	if (env.KITTY_WINDOW_ID) return "kitty"
	if (env.WEZTERM_PANE) return "wezterm"
	if (env.ALACRITTY_WINDOW_ID) return "alacritty"
	if (env.GHOSTTY_RESOURCES_DIR) return "ghostty"
	if (env.GNOME_TERMINAL_SERVICE) return "gnome-terminal"

	if (termProgram === "yakuake") return "yakuake"

	if (env.KONSOLE_VERSION) return "konsole"

	if (termProgram === "warpterminal") return "warp"
	if (termProgram === "foot") return "foot"

	return null
}

type QdbusCommandResult = {
	exitCode: number
	stderr: string
}
type RunQdbusCommand = (args: string[]) => QdbusCommandResult | Promise<QdbusCommandResult>

export function buildYakuakeCommandSequence(launchScriptPath: string): string[][] {
	return [
		["qdbus6", "org.kde.yakuake", "/yakuake/sessions", "addSession"],
		["qdbus6", "org.kde.yakuake", "/yakuake/sessions", "runCommand", launchScriptPath],
	]
}

async function runQdbusCommandWithBun(args: string[]): Promise<QdbusCommandResult> {
	const result = Bun.spawnSync(args)
	return {
		exitCode: result.exitCode,
		stderr: result.stderr.toString(),
	}
}

export async function openYakuakeTerminal(
	launchScriptPath: string,
	options?: {
		runCommand?: RunQdbusCommand
	},
): Promise<TerminalResult> {
	const runCommand = options?.runCommand ?? runQdbusCommandWithBun

	for (const args of buildYakuakeCommandSequence(launchScriptPath)) {
		let result: QdbusCommandResult
		try {
			result = await runCommand(args)
		} catch (error) {
			return {
				success: false,
				error: `yakuake ${args[3]} failed: ${error instanceof Error ? error.message : String(error)}`,
			}
		}

		if (result.exitCode !== 0) {
			const stderr = result.stderr.trim() || "unknown qdbus error"
			return {
				success: false,
				error: `yakuake ${args[3]} failed: ${stderr}`,
			}
		}
	}

	return { success: true }
}

export async function openLinuxTerminal(cwd: string, argv?: string[]): Promise<TerminalResult> {
	if (!cwd) {
		return { success: false, error: "Working directory is required" }
	}

	const escapedCwd = escapeBash(cwd)
	const command = buildBashCommandFromArgv(argv)
	const scriptContent = wrapWithSelfCleanup(
		command ? `cd "${escapedCwd}" && ${command}\nexec bash` : `cd "${escapedCwd}"\nexec bash`,
	)

	let scriptPath: string | null = null
	let warpConfigPath: string | null = null

	const cleanupFile = async (filePath: string | null): Promise<void> => {
		if (!filePath) {
			return
		}
		try {
			await fs.rm(filePath)
		} catch {
			// Best-effort cleanup
		}
	}

	const ensureScriptPath = async (): Promise<string> => {
		if (scriptPath) {
			return scriptPath
		}

		scriptPath = path.join(
			getTempDir(),
			`worktree-${Date.now()}-${Math.random().toString(36).slice(2)}.sh`,
		)
		await Bun.write(scriptPath, scriptContent)
		await fs.chmod(scriptPath, 0o755)
		return scriptPath
	}

	try {
		const tryTerminal = async (
			name: string,
			args: string[],
		): Promise<{ tried: boolean; success: boolean }> => {
			const check = Bun.spawnSync(["which", name])
			if (check.exitCode !== 0) {
				return { tried: false, success: false }
			}

			try {
				const proc = Bun.spawn(args, {
					detached: true,
					stdio: ["ignore", "ignore", "ignore"],
				})
				proc.unref()
				return { tried: true, success: true }
			} catch {
				return { tried: true, success: false }
			}
		}

		const currentTerminal = detectCurrentLinuxTerminal()
		if (currentTerminal) {
			let result: { tried: boolean; success: boolean }

			switch (currentTerminal) {
				case "kitty": {
					const launchScriptPath = await ensureScriptPath()
					const kittyRemote = Bun.spawnSync([
						"kitty",
						"@",
						"launch",
						"--type",
						"tab",
						"--cwd",
						cwd,
						"--",
						"bash",
						launchScriptPath,
					])
					if (kittyRemote.exitCode === 0) {
						return { success: true }
					}
					result = await tryTerminal("kitty", [
						"kitty",
						"--directory",
						cwd,
						"-e",
						"bash",
						launchScriptPath,
					])
					break
				}
				case "wezterm": {
					const launchScriptPath = await ensureScriptPath()
					result = await tryTerminal("wezterm", [
						"wezterm",
						"cli",
						"spawn",
						"--cwd",
						cwd,
						"--",
						"bash",
						launchScriptPath,
					])
					break
				}
				case "alacritty": {
					const launchScriptPath = await ensureScriptPath()
					result = await tryTerminal("alacritty", [
						"alacritty",
						"--working-directory",
						cwd,
						"-e",
						"bash",
						launchScriptPath,
					])
					break
				}
				case "ghostty": {
					const launchScriptPath = await ensureScriptPath()
					result = await tryTerminal("ghostty", ["ghostty", "-e", "bash", launchScriptPath])
					break
				}
				case "warp": {
					const configName = `worktree-${Date.now()}-${Math.random().toString(36).slice(2)}`
					const configDir = getWarpLaunchConfigDir()
					const configPath = path.join(configDir, `${configName}.yaml`)
					warpConfigPath = configPath
					const configContent = buildWarpLaunchConfigYaml(configName, cwd, configPath, command)

					await fs.mkdir(configDir, { recursive: true })
					await Bun.write(configPath, configContent)

					result = await tryTerminal("warp-terminal", [
						"warp-terminal",
						`warp://launch/${encodeURIComponent(configName)}`,
					])

					if (!result.success) {
						result = await tryTerminal("warp-terminal", [
							"warp-terminal",
							`warp://launch/${encodeURIComponent(`${configName}.yaml`)}`,
						])
					}

					if (!result.success) {
						await cleanupFile(warpConfigPath)
						warpConfigPath = null
					}
					break
				}
				case "foot": {
					const launchScriptPath = await ensureScriptPath()
					result = await tryTerminal("foot", [
						"foot",
						"--working-directory",
						cwd,
						"bash",
						launchScriptPath,
					])
					break
				}
				case "gnome-terminal": {
					const launchScriptPath = await ensureScriptPath()
					result = await tryTerminal("gnome-terminal", [
						"gnome-terminal",
						"--working-directory",
						cwd,
						"--",
						"bash",
						launchScriptPath,
					])
					break
				}
				case "konsole": {
					const launchScriptPath = await ensureScriptPath()
					result = await tryTerminal("konsole", [
						"konsole",
						"--workdir",
						cwd,
						"-e",
						"bash",
						launchScriptPath,
					])
					break
				}
				case "yakuake": {
					const launchScriptPath = await ensureScriptPath()
					const yakuakeResult = await openYakuakeTerminal(launchScriptPath)
					result = { tried: true, success: yakuakeResult.success }
					break
				}
				default:
					result = { tried: false, success: false }
			}

			if (result.success) {
				return { success: true }
			}
		}

		const launchScriptPath = await ensureScriptPath()

		const xdgResult = await tryTerminal("xdg-terminal-exec", [
			"xdg-terminal-exec",
			"--",
			"bash",
			launchScriptPath,
		])
		if (xdgResult.success) return { success: true }

		const xteResult = await tryTerminal("x-terminal-emulator", [
			"x-terminal-emulator",
			"-e",
			"bash",
			launchScriptPath,
		])
		if (xteResult.success) return { success: true }

		const modernTerminals: Array<{ name: string; args: string[] }> = [
			{ name: "kitty", args: ["kitty", "--directory", cwd, "-e", "bash", launchScriptPath] },
			{
				name: "alacritty",
				args: ["alacritty", "--working-directory", cwd, "-e", "bash", launchScriptPath],
			},
			{
				name: "wezterm",
				args: ["wezterm", "cli", "spawn", "--cwd", cwd, "--", "bash", launchScriptPath],
			},
			{ name: "ghostty", args: ["ghostty", "-e", "bash", launchScriptPath] },
			{ name: "foot", args: ["foot", "--working-directory", cwd, "bash", launchScriptPath] },
		]

		for (const { name, args } of modernTerminals) {
			const result = await tryTerminal(name, args)
			if (result.success) return { success: true }
		}

		const deTerminals: Array<{ name: string; args: string[] }> = [
			{
				name: "gnome-terminal",
				args: ["gnome-terminal", "--working-directory", cwd, "--", "bash", launchScriptPath],
			},
			{ name: "konsole", args: ["konsole", "--workdir", cwd, "-e", "bash", launchScriptPath] },
			{
				name: "xfce4-terminal",
				args: ["xfce4-terminal", "--working-directory", cwd, "-x", "bash", launchScriptPath],
			},
		]

		for (const { name, args } of deTerminals) {
			const result = await tryTerminal(name, args)
			if (result.success) return { success: true }
		}

		const xtermResult = await tryTerminal("xterm", ["xterm", "-e", "bash", launchScriptPath])
		if (xtermResult.success) return { success: true }

		await cleanupFile(scriptPath)
		await cleanupFile(warpConfigPath)
		scriptPath = null
		warpConfigPath = null
		return { success: false, error: "No terminal emulator found" }
	} catch (error) {
		await cleanupFile(scriptPath)
		await cleanupFile(warpConfigPath)
		return {
			success: false,
			error: `Failed to spawn terminal: ${error instanceof Error ? error.message : String(error)}`,
		}
	}
}

export async function openWindowsTerminal(cwd: string, argv?: string[]): Promise<TerminalResult> {
	if (!cwd) {
		return { success: false, error: "Working directory is required" }
	}

	const escapedCwd = escapeBatch(cwd)
	const command = buildBatchCommandFromArgv(argv)
	const scriptContent = wrapBatchWithSelfCleanup(
		command ? `cd /d "${escapedCwd}"\r\n${command}\r\ncmd /k` : `cd /d "${escapedCwd}"\r\ncmd /k`,
	)

	const scriptPath = path.join(
		getTempDir(),
		`worktree-${Date.now()}-${Math.random().toString(36).slice(2)}.bat`,
	)
	await Bun.write(scriptPath, scriptContent)
	await fs.chmod(scriptPath, 0o755)

	try {
		const wtCheck = Bun.spawnSync(["where", "wt"], {
			stdout: "pipe",
			stderr: "pipe",
		})

		if (wtCheck.exitCode === 0) {
			try {
				const proc = Bun.spawn(["wt.exe", "-d", cwd, "cmd", "/k", scriptPath], {
					detached: true,
					stdio: ["ignore", "ignore", "ignore"],
				})
				proc.unref()
				return { success: true }
			} catch {
				// Fall through to cmd.exe
			}
		}

		try {
			const proc = Bun.spawn(["cmd", "/c", "start", "", scriptPath], {
				detached: true,
				stdio: ["ignore", "ignore", "ignore"],
			})
			proc.unref()
			return { success: true }
		} catch (error) {
			try {
				await fs.rm(scriptPath)
			} catch {
				// Best-effort cleanup
			}
			return {
				success: false,
				error: error instanceof Error ? error.message : String(error),
			}
		}
	} catch (error) {
		return {
			success: false,
			error: `Failed to spawn terminal: ${error instanceof Error ? error.message : String(error)}`,
		}
	}
}

export async function openWSLTerminal(cwd: string, argv?: string[]): Promise<TerminalResult> {
	if (!cwd) {
		return { success: false, error: "Working directory is required" }
	}

	const escapedCwd = escapeBash(cwd)
	const command = buildBashCommandFromArgv(argv)
	const scriptContent = wrapWithSelfCleanup(
		command ? `cd "${escapedCwd}" && ${command}\nexec bash` : `cd "${escapedCwd}"\nexec bash`,
	)

	const scriptPath = path.join(
		getTempDir(),
		`worktree-${Date.now()}-${Math.random().toString(36).slice(2)}.sh`,
	)
	await Bun.write(scriptPath, scriptContent)
	await fs.chmod(scriptPath, 0o755)

	try {
		const wtResult = Bun.spawnSync(["which", "wt.exe"])
		if (wtResult.exitCode === 0) {
			try {
				const proc = Bun.spawn(["wt.exe", "-d", cwd, "bash", scriptPath], {
					detached: true,
					stdio: ["ignore", "ignore", "ignore"],
				})
				proc.unref()
				return { success: true }
			} catch {
				// Fall through to bash
			}
		}

		try {
			const proc = Bun.spawn(["bash", scriptPath], {
				cwd,
				detached: true,
				stdio: ["ignore", "ignore", "ignore"],
			})
			proc.unref()
			return { success: true }
		} catch (error) {
			try {
				await fs.rm(scriptPath)
			} catch {
				// Best-effort cleanup
			}
			return {
				success: false,
				error: error instanceof Error ? error.message : String(error),
			}
		}
	} catch (error) {
		return {
			success: false,
			error: `Failed to spawn terminal: ${error instanceof Error ? error.message : String(error)}`,
		}
	}
}

export async function openTerminal(
	cwd: string,
	argv?: string[],
	windowName?: string,
	options?: {
		detectTerminalType?: () => TerminalType
		openCmuxTerminalWithState?: (
			cwd: string,
			argv?: string[],
		) => Promise<CmuxTerminalExecutionResult>
		openPlatformTerminal?: (cwd: string, argv?: string[]) => Promise<TerminalResult>
	},
): Promise<TerminalResult> {
	const terminalType = options?.detectTerminalType?.() ?? detectTerminalType()
	if (terminalType === "cmux") {
		const cmuxResult = await (options?.openCmuxTerminalWithState ?? openCmuxTerminalWithState)(
			cwd,
			argv,
		)
		if (cmuxResult.terminalResult.success) {
			return cmuxResult.terminalResult
		}

		if (!cmuxResult.hasStateMutation) {
			return (options?.openPlatformTerminal ?? openPlatformTerminal)(cwd, argv)
		}

		return cmuxResult.terminalResult
	}

	return openTerminalByType(terminalType, cwd, argv, windowName)
}

async function openPlatformTerminal(cwd: string, argv?: string[]): Promise<TerminalResult> {
	const platformTerminalType = detectPlatformTerminalType()
	return openTerminalByType(platformTerminalType, cwd, argv)
}

async function openTerminalByType(
	terminalType: Exclude<TerminalType, "cmux">,
	cwd: string,
	argv?: string[],
	windowName?: string,
): Promise<TerminalResult> {
	if (terminalType === "tmux") {
		return openTmuxWindow({
			windowName: windowName || "worktree",
			cwd,
			argv,
		})
	}

	switch (terminalType) {
		case "macos":
			return openMacOSTerminal(cwd, argv)

		case "windows":
			if (process.platform === "linux" && isInsideWSL()) {
				return openWSLTerminal(cwd, argv)
			}
			return openWindowsTerminal(cwd, argv)

		case "linux-desktop":
			return openLinuxTerminal(cwd, argv)

		default:
			return { success: false, error: `Unsupported terminal type: ${terminalType}` }
	}
}
