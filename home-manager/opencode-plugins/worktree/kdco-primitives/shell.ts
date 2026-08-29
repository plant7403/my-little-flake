const SHELL_FORBIDDEN_CHARS = /[\x00]/

export function assertShellSafe(value: string, context: string): void {
	if (SHELL_FORBIDDEN_CHARS.test(value)) {
		throw new Error(
			`${context} contains null bytes which cannot be safely escaped for shell execution`,
		)
	}
}

export function escapeBash(str: string): string {
	assertShellSafe(str, "Bash argument")
	return str
		.replace(/\\/g, "\\\\")
		.replace(/"/g, '\\"')
		.replace(/\$/g, "\\$")
		.replace(/`/g, "\\`")
		.replace(/!/g, "\\!")
		.replace(/\n/g, " ")
		.replace(/\r/g, " ")
}

export function escapeAppleScript(str: string): string {
	assertShellSafe(str, "AppleScript argument")
	return str
		.replace(/\\/g, "\\\\")
		.replace(/"/g, '\\"')
		.replace(/\n/g, " ")
		.replace(/\r/g, " ")
}

export function escapeBatch(str: string): string {
	assertShellSafe(str, "Batch argument")
	return str
		.replace(/%/g, "%%")
		.replace(/\^/g, "^^")
		.replace(/&/g, "^&")
		.replace(/</g, "^<")
		.replace(/>/g, "^>")
		.replace(/\|/g, "^|")
}
