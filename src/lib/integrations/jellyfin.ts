import { libraryUser, type JellyfinItem, type JellyfinUser } from "@/lib/jellyfin/items";
import { unreachableMessage } from "./reach";
import { IntegrationError, type Provider } from "./types";

export interface JellyfinConfig {
  url: string;
  /** An API key, or the access token a username and password signed in for. */
  token: string;
  /** Whose library Hearth reads. */
  userId: string;
}

/** Jellyfin wants every client to name itself; the token goes in the same header. */
const authorization = (token?: string) => `MediaBrowser Client="Hearth", Device="Hearth", DeviceId="hearth", Version="1.0"${token ? `, Token="${token}"` : ""}`;

async function call<T>(base: URL, path: string, token: string | undefined, init: RequestInit = {}): Promise<T> {
  let response: Response;
  try {
    response = await fetch(new URL(path, base), {
      ...init, cache: "no-store", signal: init.signal ?? AbortSignal.timeout(10_000),
      headers: { Authorization: authorization(token), "Content-Type": "application/json", Accept: "application/json" },
    });
  } catch {
    throw new IntegrationError(unreachableMessage("Jellyfin", base));
  }
  if (response.status === 401) throw new IntegrationError(token ? "Jellyfin rejected the API key or sign in. Connect it again in Settings." : "Jellyfin did not accept that username and password.");
  if (!response.ok) throw new IntegrationError(`Jellyfin answered with ${response.status} ${response.statusText}.`);
  return response.json() as Promise<T>;
}

const baseOf = (url: string) => new URL(url.endsWith("/") ? url : `${url}/`);

/** Signs in with an API key or a username and password, and finds whose library to read. */
export async function connectJellyfin(input: { url: string; apiKey?: string; username?: string; password?: string }): Promise<JellyfinConfig> {
  const base = baseOf(input.url);
  if (input.apiKey) {
    const user = libraryUser(await call<JellyfinUser[]>(base, "Users", input.apiKey));
    if (!user) throw new IntegrationError("That Jellyfin server has no users yet.");
    return { url: input.url, token: input.apiKey, userId: user.Id };
  }
  const answer = await call<{ AccessToken?: string; User?: { Id?: string } }>(base, "Users/AuthenticateByName", undefined, {
    method: "POST", body: JSON.stringify({ Username: input.username ?? "", Pw: input.password ?? "" }),
  });
  if (!answer.AccessToken || !answer.User?.Id) throw new IntegrationError("Jellyfin did not sign in.");
  return { url: input.url, token: answer.AccessToken, userId: answer.User.Id };
}

/** A Jellyfin server's music, read as one user. It has no devices: its music plays on the home's speakers. */
export class JellyfinProvider implements Provider {
  private readonly base: URL;

  constructor(readonly integrationId: string, private readonly config: JellyfinConfig) {
    this.base = baseOf(config.url);
  }

  private get<T>(path: string, params: Record<string, string> = {}) {
    return call<T>(this.base, `${path}?${new URLSearchParams(params)}`, this.config.token);
  }

  async check() {
    await this.get(`Users/${encodeURIComponent(this.config.userId)}`);
  }

  async listDevices() {
    return { devices: [], unsupported: {} };
  }

  async execute(): Promise<void> {
    throw new IntegrationError("Jellyfin has no devices to control.");
  }

  async items(params: Record<string, string>) {
    const answer = await this.get<{ Items?: JellyfinItem[] }>("Items", { userId: this.config.userId, Recursive: "true", Fields: "PrimaryImageAspectRatio", Limit: "300", ...params });
    return answer.Items ?? [];
  }

  async artists(params: Record<string, string> = {}) {
    const answer = await this.get<{ Items?: JellyfinItem[] }>("Artists/AlbumArtists", { userId: this.config.userId, SortBy: "SortName", Limit: "300", ...params });
    return answer.Items ?? [];
  }

  async playlistItems(playlistId: string) {
    const answer = await this.get<{ Items?: JellyfinItem[] }>(`Playlists/${encodeURIComponent(playlistId)}/Items`, { userId: this.config.userId, Limit: "300" });
    return answer.Items ?? [];
  }

  async item(itemId: string) {
    return this.get<JellyfinItem>(`Items/${encodeURIComponent(itemId)}`, { userId: this.config.userId });
  }

  /** A cover or a song straight from Jellyfin, with the token added here so it never reaches the browser or the speaker. */
  async media(path: string, params: Record<string, string>, init: { signal: AbortSignal; method?: string; range?: string | null }) {
    try {
      return await fetch(new URL(`${path}?${new URLSearchParams(params)}`, this.base), {
        method: init.method ?? "GET", cache: "no-store", signal: init.signal,
        headers: { Authorization: authorization(this.config.token), ...(init.range ? { Range: init.range } : {}) },
      });
    } catch {
      throw new IntegrationError(unreachableMessage("Jellyfin", this.base));
    }
  }

  image(itemId: string, tag: string, signal: AbortSignal) {
    return this.media(`Items/${encodeURIComponent(itemId)}/Images/Primary`, { tag, maxHeight: "600", quality: "90" }, { signal });
  }

  /** Jellyfin's universal audio endpoint: the file as it is when the speaker plays its format, otherwise MP3. */
  stream(itemId: string, init: { signal: AbortSignal; method?: string; range?: string | null }) {
    return this.media(`Audio/${encodeURIComponent(itemId)}/universal`, {
      UserId: this.config.userId, DeviceId: "hearth", Container: "mp3,aac,m4a|aac,flac,ogg,wav", TranscodingContainer: "mp3", TranscodingProtocol: "http",
      AudioCodec: "mp3", MaxStreamingBitrate: "320000",
    }, init);
  }
}
