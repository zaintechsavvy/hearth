import { NextResponse } from "next/server";
import { HOMEKIT_CAMERA_ID, MAX_SNAPSHOT_BYTES, readHomeKitSnapshot, saveHomeKitSnapshot } from "@/lib/homekit-snapshots";
import { atLeast } from "@/lib/household";
import { publish, userTopic } from "@/lib/live/bus";
import { getHome } from "@/lib/session";

const isJpeg = (data: Uint8Array) => data[0] === 0xff && data[1] === 0xd8 && data[2] === 0xff;

async function signedInMember() {
  const home = await getHome();
  if (!home) return { home: null, refused: NextResponse.json({ error: "Sign in to continue." }, { status: 401 }) };
  if (!atLeast(home.role, "member")) return { home: null, refused: NextResponse.json({ error: "Guests cannot see this." }, { status: 403 }) };
  return { home, refused: null };
}

/** Reads the body, giving up once it passes `max` bytes. */
async function readUpTo(request: Request, max: number) {
  const reader = request.body?.getReader();
  if (!reader) return new Uint8Array();
  const chunks: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { value, done } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > max) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  const data = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) {
    data.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return data;
}

/** The latest picture the Hearth app sent of an Apple Home camera, by the id in the tile's `homekit:` link. */
export async function GET(_request: Request, { params }: RouteContext<"/api/v1/homekit/cameras/[id]/snapshot">) {
  const { home, refused } = await signedInMember();
  if (refused) return refused;
  const row = await readHomeKitSnapshot(home.homeId, (await params).id);
  if (!row) return NextResponse.json({ error: "No picture of this camera yet." }, { status: 404 });
  return new Response(new Uint8Array(row.image), {
    headers: { "Content-Type": "image/jpeg", "Cache-Control": "private, max-age=30", "Last-Modified": row.takenAt.toUTCString() },
  });
}

/** Keeps the Hearth app's latest picture of an Apple Home camera: the raw JPEG as the body, up to 600 KB. */
export async function PUT(request: Request, { params }: RouteContext<"/api/v1/homekit/cameras/[id]/snapshot">) {
  const { home, refused } = await signedInMember();
  if (refused) return refused;
  const { id } = await params;
  if (!HOMEKIT_CAMERA_ID.test(id)) return NextResponse.json({ error: "Use the camera id from the tile's homekit: link." }, { status: 400 });
  if (request.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "image/jpeg") return NextResponse.json({ error: "Send the picture as image/jpeg." }, { status: 415 });
  const tooLarge = NextResponse.json({ error: "Keep the picture under 600 KB." }, { status: 413 });
  if (Number(request.headers.get("content-length")) > MAX_SNAPSHOT_BYTES) return tooLarge;
  const data = await readUpTo(request, MAX_SNAPSHOT_BYTES);
  if (!data) return tooLarge;
  if (!isJpeg(data)) return NextResponse.json({ error: "That is not a JPEG." }, { status: 400 });
  const takenAt = await saveHomeKitSnapshot(home.homeId, id, data);
  publish(userTopic(home.homeId));
  return NextResponse.json({ ok: true, takenAt: takenAt.toISOString() });
}
