import * as crypto from "node:crypto"
import { stat } from "node:fs/promises"
import * as path from "node:path"
import { logWarn } from "./log-warn"
import type { OpencodeClient } from "./types"
import { TimeoutError, withTimeout } from "./with-timeout"

function hashPath(projectRoot: string): string {
	const hash = crypto.createHash("sha256").update(projectRoot).digest("hex")
	return hash.slice(0, 16)
}

export async function getProjectId(projectRoot: string, client?: OpencodeClient): Promise<string> {
	if (!projectRoot || typeof projectRoot !== "string") {
		throw new Error("getProjectId: projectRoot is required and must be a string")
	}

	const gitPath = path.join(projectRoot, ".git")
	const gitStat = await stat(gitPath).catch(() => null)

	if (!gitStat) {
		logWarn(client, "project-id", `No .git found at ${projectRoot}, using path hash`)
		return hashPath(projectRoot)
	}

	let gitDir = gitPath

	if (gitStat.isFile()) {
		const content = await Bun.file(gitPath).text()
		const match = content.match(/^gitdir:\s*(.+)$/m)

		if (!match) {
			throw new Error(`getProjectId: .git file exists but has invalid format at ${gitPath}`)
		}

		const gitdirPath = match[1].trim()
		const resolvedGitdir = path.resolve(projectRoot, gitdirPath)
		const commondirPath = path.join(resolvedGitdir, "commondir")
		const commondirFile = Bun.file(commondirPath)

		if (await commondirFile.exists()) {
			const commondirContent = (await commondirFile.text()).trim()
			gitDir = path.resolve(resolvedGitdir, commondirContent)
		} else {
			gitDir = path.resolve(resolvedGitdir, "../..")
		}

		const gitDirStat = await stat(gitDir).catch(() => null)
		if (!gitDirStat?.isDirectory()) {
			throw new Error(`getProjectId: Resolved gitdir ${gitDir} is not a directory`)
		}
	}

	const cacheFile = path.join(gitDir, "opencode")
	const cache = Bun.file(cacheFile)

	if (await cache.exists()) {
		const cached = (await cache.text()).trim()
		if (/^[a-f0-9]{40}$/i.test(cached) || /^[a-f0-9]{16}$/i.test(cached)) {
			return cached
		}
		logWarn(client, "project-id", `Invalid cache content at ${cacheFile}, regenerating`)
	}

	try {
		const proc = Bun.spawn(["git", "rev-list", "--max-parents=0", "--all"], {
			cwd: projectRoot,
			stdout: "pipe",
			stderr: "pipe",
			env: { ...process.env, GIT_DIR: undefined, GIT_WORK_TREE: undefined },
		})

		const timeoutMs = 5000
		const exitCode = await withTimeout(proc.exited, timeoutMs, `git rev-list timed out`).catch(
			(e) => {
				if (e instanceof TimeoutError) {
					proc.kill()
				}
				return 1
			},
		)

		if (exitCode === 0) {
			const output = await new Response(proc.stdout).text()
			const roots = output
				.split("\n")
				.filter(Boolean)
				.map((x) => x.trim())
				.sort()

			if (roots.length > 0 && /^[a-f0-9]{40}$/i.test(roots[0])) {
				const projectId = roots[0]
				try {
					await Bun.write(cacheFile, projectId)
				} catch (e) {
					logWarn(client, "project-id", `Failed to cache project ID: ${e}`)
				}
				return projectId
			}
		} else {
			const stderr = await new Response(proc.stderr).text()
			logWarn(client, "project-id", `git rev-list failed (${exitCode}): ${stderr.trim()}`)
		}
	} catch (error) {
		logWarn(client, "project-id", `git command failed: ${error}`)
	}

	return hashPath(projectRoot)
}
