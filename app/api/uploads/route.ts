/**
 * POST /api/uploads — accepts multipart file uploads from the web app,
 * stores them under PATHS.data/uploads/<batch>/<filename>, and returns
 * the saved absolute server paths for insertion into the chat composer.
 */
import { randomUUID } from "node:crypto";
import * as fs from "node:fs/promises";
import * as path from "node:path";
import { PATHS } from "@/config.ts";
import { FormBodyLimitError, readBoundedFormData } from "@/lib/bounded-form-data.ts";

export const dynamic = "force-dynamic";

const MAX_UPLOAD_FILES = 20;
const MAX_UPLOAD_FILE_BYTES = 50 * 1024 * 1024; // 50 MiB per file
const MAX_UPLOAD_BODY_BYTES = 100 * 1024 * 1024; // 100 MiB total request

function sanitizeFileName(raw: string): string {
	const base = path.basename(raw).replace(/[\0/\\]/g, "_").trim();
	if (!base || base === "." || base === "..") return "upload";
	return base;
}

export async function POST(request: Request) {
	let formData: FormData;
	try {
		formData = await readBoundedFormData(request, MAX_UPLOAD_BODY_BYTES);
	} catch (error) {
		const oversized = error instanceof FormBodyLimitError;
		return Response.json(
			{ error: oversized ? "Upload exceeds the 100 MiB total limit." : "Could not read uploaded files." },
			{ status: oversized ? 413 : 400 },
		);
	}

	const files = formData.getAll("files").filter((entry): entry is File => entry instanceof File && entry.size > 0);
	if (files.length === 0) {
		return Response.json({ error: "No non-empty files were provided." }, { status: 400 });
	}
	if (files.length > MAX_UPLOAD_FILES) {
		return Response.json({ error: `Too many files (max ${MAX_UPLOAD_FILES} per upload).` }, { status: 400 });
	}
	for (const file of files) {
		if (file.size > MAX_UPLOAD_FILE_BYTES) {
			return Response.json(
				{ error: `"${file.name}" exceeds the 50 MiB per-file limit.` },
				{ status: 413 },
			);
		}
	}

	const batchDir = path.join(/* turbopackIgnore: true */ PATHS.data, "uploads", `${Date.now()}-${randomUUID().slice(0, 8)}`);
	await fs.mkdir(/* turbopackIgnore: true */ batchDir, { recursive: true });

	const paths: string[] = [];
	const usedNames = new Set<string>();
	for (const file of files) {
		let name = sanitizeFileName(file.name);
		if (usedNames.has(name)) {
			const ext = path.extname(name);
			const stem = ext ? name.slice(0, -ext.length) : name;
			let n = 2;
			while (usedNames.has(`${stem}-${n}${ext}`)) n++;
			name = `${stem}-${n}${ext}`;
		}
		usedNames.add(name);
		const targetPath = path.join(/* turbopackIgnore: true */ batchDir, name);
		const bytes = Buffer.from(await file.arrayBuffer());
		await fs.writeFile(/* turbopackIgnore: true */ targetPath, bytes);
		paths.push(targetPath);
	}

	return Response.json({ paths });
}
