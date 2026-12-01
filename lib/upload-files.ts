/** Upload browser-selected files to /api/uploads and return server paths. */
export async function uploadAttachmentFiles(files: readonly File[]): Promise<{ paths: string[]; error?: string }> {
	if (files.length === 0) return { paths: [] };
	const body = new FormData();
	for (const file of files) {
		body.append("files", file, file.name);
	}
	try {
		const res = await fetch("/api/uploads", { method: "POST", body });
		const data = (await res.json().catch(() => ({}))) as { paths?: unknown; error?: unknown };
		if (!res.ok) {
			return {
				paths: [],
				error: typeof data.error === "string" ? data.error : `Upload failed (${res.status}).`,
			};
		}
		const paths = Array.isArray(data.paths)
			? data.paths.filter((p): p is string => typeof p === "string" && p.length > 0)
			: [];
		if (paths.length === 0) {
			return { paths: [], error: "Upload succeeded but returned no file paths." };
		}
		return { paths };
	} catch {
		return { paths: [], error: "Could not upload files. Check your connection and try again." };
	}
}
