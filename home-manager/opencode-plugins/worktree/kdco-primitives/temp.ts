import * as fsSync from "node:fs"
import * as os from "node:os"

export function getTempDir(): string {
	return fsSync.realpathSync.native(os.tmpdir())
}
