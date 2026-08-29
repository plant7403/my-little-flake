import type { OpencodeClient } from "./types"

export function logWarn(
	client: OpencodeClient | undefined,
	service: string,
	message: string,
): void {
	if (!client) {
		console.warn(`[${service}] ${message}`)
		return
	}

	client.app
		.log({
			body: { service, level: "warn", message },
		})
		.catch(() => {})
}
