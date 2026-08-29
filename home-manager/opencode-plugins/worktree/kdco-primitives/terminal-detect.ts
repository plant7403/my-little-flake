export function isInsideTmux(): boolean {
	return !!process.env.TMUX
}

export type CmuxContext = {
	socketPath: string
	socketMode: string
	workspaceId: string | undefined
}

export type CmuxEnvironment = Record<string, string | undefined>

export type ResolveExecutable = (command: string) => string | null | undefined

export function detectCmuxContext(env: CmuxEnvironment = process.env): CmuxContext {
	return {
		socketPath: env.CMUX_SOCKET_PATH ?? "",
		socketMode: env.CMUX_SOCKET_MODE ?? "",
		workspaceId: env.CMUX_WORKSPACE_ID,
	}
}

export function canUseCmuxWorkflow(
	env: CmuxEnvironment = process.env,
	resolveExecutable?: ResolveExecutable,
	cmuxCommand?: string,
): boolean {
	if (env.CMUX_WORKSPACE_ID) {
		return true
	}

	if (env.CMUX_SOCKET_PATH && env.CMUX_SOCKET_MODE === "allowAll") {
		const cmd = cmuxCommand ?? "cmux"
		const resolved = resolveExecutable?.(cmd)
		if (resolved) {
			return true
		}
	}

	return false
}
