import { Database } from "bun:sqlite"
import { mkdirSync } from "node:fs"
import * as os from "node:os"
import * as path from "node:path"
import { z } from "zod"
import type { OpencodeClient } from "../kdco-primitives"
import { getProjectId, logWarn } from "../kdco-primitives"
import { parsePersistedLaunchMetadata, serializePersistedLaunchMetadata } from "./launch-context"

export interface Session {
	id: string
	branch: string
	path: string
	createdAt: string
	launchMode: "plain" | "ocx"
	profile: string | null
	ocxBin: string | null
}

export type SessionInput = Omit<Session, "launchMode" | "profile" | "ocxBin"> & {
	launchMode?: "plain" | "ocx"
	profile?: string | null
	ocxBin?: string | null
}

export interface PendingSpawn {
	branch: string
	path: string
	sessionId: string
}

export interface PendingDelete {
	branch: string
	path: string
}

const sessionSchema = z.object({
	id: z.string().min(1),
	branch: z.string().min(1),
	path: z.string().min(1),
	createdAt: z.string().min(1),
	launchMode: z.enum(["plain", "ocx"]).optional(),
	profile: z.string().nullable().optional(),
	ocxBin: z.string().nullable().optional(),
})

const pendingSpawnSchema = z.object({
	branch: z.string().min(1),
	path: z.string().min(1),
	sessionId: z.string().min(1),
})

const pendingDeleteSchema = z.object({
	branch: z.string().min(1),
	path: z.string().min(1),
})

function getWorktreeBaseDirectory(): string {
	return path.join(os.homedir(), ".local", "share", "opencode", "worktree")
}

export async function getWorktreePath(
	projectRoot: string,
	branch: string,
	basePath?: string,
): Promise<string> {
	if (!branch || typeof branch !== "string") {
		throw new Error("branch is required")
	}
	const projectId = await getProjectId(projectRoot)
	return path.join(basePath ?? getWorktreeBaseDirectory(), projectId, branch)
}

function getDbDirectory(): string {
	const home = os.homedir()
	return path.join(home, ".local", "share", "opencode", "plugins", "worktree")
}

async function getDbPath(projectRoot: string): Promise<string> {
	const projectId = await getProjectId(projectRoot)
	return path.join(getDbDirectory(), `${projectId}.sqlite`)
}

export async function initStateDb(projectRoot: string): Promise<Database> {
	if (!projectRoot || typeof projectRoot !== "string") {
		throw new Error("initStateDb requires a valid project root path")
	}

	const dbPath = await getDbPath(projectRoot)
	const dbDir = path.dirname(dbPath)

	mkdirSync(dbDir, { recursive: true })

	const db = new Database(dbPath)

	db.exec("PRAGMA journal_mode=WAL")
	db.exec("PRAGMA busy_timeout=5000")

	db.exec(`
		CREATE TABLE IF NOT EXISTS sessions (
			id TEXT PRIMARY KEY,
			branch TEXT NOT NULL,
			path TEXT NOT NULL,
			created_at TEXT NOT NULL,
			launch_mode TEXT,
			profile TEXT,
			ocx_bin TEXT
		)
	`)

	ensureSessionLaunchMetadataColumns(db)

	db.exec(`
		CREATE TABLE IF NOT EXISTS pending_operations (
			id INTEGER PRIMARY KEY CHECK (id = 1),
			type TEXT NOT NULL,
			branch TEXT NOT NULL,
			path TEXT NOT NULL,
			session_id TEXT
		)
	`)

	return db
}

function ensureSessionLaunchMetadataColumns(db: Database): void {
	const tableInfo = db.prepare("PRAGMA table_info(sessions)").all() as Array<{ name?: string }>
	const sessionColumns = new Set(tableInfo.map((column) => column.name).filter(Boolean))

	if (!sessionColumns.has("launch_mode")) {
		addSessionColumn(db, "launch_mode", "ALTER TABLE sessions ADD COLUMN launch_mode TEXT")
	}

	if (!sessionColumns.has("profile")) {
		addSessionColumn(db, "profile", "ALTER TABLE sessions ADD COLUMN profile TEXT")
	}

	if (!sessionColumns.has("ocx_bin")) {
		addSessionColumn(db, "ocx_bin", "ALTER TABLE sessions ADD COLUMN ocx_bin TEXT")
	}
}

function addSessionColumn(db: Database, columnName: string, sql: string): void {
	try {
		db.exec(sql)
	} catch (error) {
		if (isDuplicateColumnError(error, columnName)) {
			return
		}
		throw error
	}
}

function isDuplicateColumnError(error: unknown, columnName: string): boolean {
	if (!(error instanceof Error)) {
		return false
	}

	const normalizedMessage = error.message.toLowerCase()
	return (
		normalizedMessage.includes("duplicate column name") &&
		normalizedMessage.includes(columnName.toLowerCase())
	)
}

function normalizeSessionRow(row: Record<string, string | null>): Session {
	const launchMetadata = parsePersistedLaunchMetadata({
		launchMode: row.launchMode,
		profile: row.profile,
		ocxBin: row.ocxBin,
	})
	const serialized = serializePersistedLaunchMetadata(launchMetadata)

	return {
		id: String(row.id),
		branch: String(row.branch),
		path: String(row.path),
		createdAt: String(row.createdAt),
		launchMode: serialized.launchMode,
		profile: serialized.profile,
		ocxBin: serialized.ocxBin,
	}
}

export function addSession(db: Database, session: SessionInput): void {
	const parsed = sessionSchema.parse(session)
	const launchMetadata = parsePersistedLaunchMetadata({
		launchMode: parsed.launchMode,
		profile: parsed.profile,
		ocxBin: parsed.ocxBin,
	})
	const serializedLaunchMetadata = serializePersistedLaunchMetadata(launchMetadata)

	const stmt = db.prepare(`
		INSERT OR REPLACE INTO sessions (id, branch, path, created_at, launch_mode, profile, ocx_bin)
		VALUES ($id, $branch, $path, $createdAt, $launchMode, $profile, $ocxBin)
	`)

	stmt.run({
		$id: parsed.id,
		$branch: parsed.branch,
		$path: parsed.path,
		$createdAt: parsed.createdAt,
		$launchMode: serializedLaunchMetadata.launchMode,
		$profile: serializedLaunchMetadata.profile,
		$ocxBin: serializedLaunchMetadata.ocxBin,
	})
}

export function getSession(db: Database, sessionId: string): Session | null {
	if (!sessionId) return null

	const stmt = db.prepare(`
		SELECT id, branch, path, created_at as createdAt, launch_mode as launchMode, profile, ocx_bin as ocxBin
		FROM sessions
		WHERE id = $id
	`)

	const row = stmt.get({ $id: sessionId }) as Record<string, string | null> | null
	if (!row) return null

	return normalizeSessionRow(row)
}

export function removeSession(db: Database, branch: string): void {
	if (!branch) return

	const stmt = db.prepare(`DELETE FROM sessions WHERE branch = $branch`)
	stmt.run({ $branch: branch })
}

export function getAllSessions(db: Database): Session[] {
	const stmt = db.prepare(`
		SELECT id, branch, path, created_at as createdAt, launch_mode as launchMode, profile, ocx_bin as ocxBin
		FROM sessions
		ORDER BY created_at ASC
	`)

	const rows = stmt.all() as Array<Record<string, string | null>>
	return rows.map((row) => normalizeSessionRow(row))
}

export function setPendingSpawn(db: Database, spawn: PendingSpawn, client?: OpencodeClient): void {
	const parsed = pendingSpawnSchema.parse(spawn)

	const existingSpawn = getPendingSpawn(db)
	const existingDelete = getPendingDelete(db)

	if (existingSpawn) {
		logWarn(
			client,
			"worktree",
			`Replacing pending spawn: "${existingSpawn.branch}" → "${parsed.branch}"`,
		)
	} else if (existingDelete) {
		logWarn(
			client,
			"worktree",
			`Pending spawn replacing pending delete for: "${existingDelete.branch}"`,
		)
	}

	const stmt = db.prepare(`
		INSERT OR REPLACE INTO pending_operations (id, type, branch, path, session_id)
		VALUES (1, 'spawn', $branch, $path, $sessionId)
	`)

	stmt.run({
		$branch: parsed.branch,
		$path: parsed.path,
		$sessionId: parsed.sessionId,
	})
}

export function getPendingSpawn(db: Database): PendingSpawn | null {
	const stmt = db.prepare(`
		SELECT type, branch, path, session_id as sessionId
		FROM pending_operations
		WHERE id = 1 AND type = 'spawn'
	`)

	const row = stmt.get() as Record<string, string> | null
	if (!row) return null

	return {
		branch: row.branch,
		path: row.path,
		sessionId: row.sessionId,
	}
}

export function clearPendingSpawn(db: Database): void {
	const stmt = db.prepare(`DELETE FROM pending_operations WHERE id = 1 AND type = 'spawn'`)
	stmt.run()
}

export function setPendingDelete(db: Database, del: PendingDelete, client?: OpencodeClient): void {
	const parsed = pendingDeleteSchema.parse(del)

	const existingDelete = getPendingDelete(db)
	const existingSpawn = getPendingSpawn(db)

	if (existingDelete) {
		logWarn(
			client,
			"worktree",
			`Replacing pending delete: "${existingDelete.branch}" → "${parsed.branch}"`,
		)
	} else if (existingSpawn) {
		logWarn(
			client,
			"worktree",
			`Pending delete replacing pending spawn for: "${existingSpawn.branch}"`,
		)
	}

	const stmt = db.prepare(`
		INSERT OR REPLACE INTO pending_operations (id, type, branch, path, session_id)
		VALUES (1, 'delete', $branch, $path, NULL)
	`)

	stmt.run({
		$branch: parsed.branch,
		$path: parsed.path,
	})
}

export function getPendingDelete(db: Database): PendingDelete | null {
	const stmt = db.prepare(`
		SELECT type, branch, path
		FROM pending_operations
		WHERE id = 1 AND type = 'delete'
	`)

	const row = stmt.get() as Record<string, string> | null
	if (!row) return null

	return {
		branch: row.branch,
		path: row.path,
	}
}

export function clearPendingDelete(db: Database): void {
	const stmt = db.prepare(`DELETE FROM pending_operations WHERE id = 1 AND type = 'delete'`)
	stmt.run()
}
