namespace Image {
    class Ref {
        string Url;
        UI::Texture@ Texture;

        Ref(const string &in url, UI::Texture@ &in texture = null) {
            this.Url = url;
        }
    }

    namespace Downloader {
        Ref@[] g_downloadQueue = {};
        void AddToQueue(Ref@ &in ref) {
             g_downloadQueue.InsertLast(ref);
        }

        dictionary g_textureStorage = {};
        dictionary g_inProgress = {};

        const uint NParallel = 10;

        void Run() {
            while(true) {
                while (g_downloadQueue.Length == 0) {
                    sleep(250);
                }
                while (g_downloadQueue.Length != 0) {
                    for (uint i = 0; i < g_downloadQueue.Length && i < NParallel; i++) {
                        auto ref = g_downloadQueue[i];
                        if (g_textureStorage.Exists(ref.Url)) {
                            @ref.Texture = cast<UI::Texture@>(Downloader::g_textureStorage[ref.Url]);
                            g_downloadQueue.RemoveAt(i);
                            i--;
                            continue;
                        }
                        HttpRequest@ req = null;
                        if (g_inProgress.Exists(ref.Url)) {
                            @req = cast<HttpRequest@>(g_inProgress[ref.Url]);
                        } else {
                            @req = HttpRequest(ref.Url).Start();
                            g_inProgress[ref.Url] = @req;
                        }
                        if (req.Req.Finished()) {
                            try {
                                UI::Texture@ texture = UI::LoadTexture(req.Req.Buffer());
                                g_textureStorage[ref.Url] = @texture;
                                @ref.Texture = texture;
                                g_downloadQueue.RemoveAt(i);
                                i--;
                                g_inProgress.Delete(ref.Url);
                            } catch {
                                warn("Download image exception: " + getExceptionInfo());
                            }
                        }
                        yield();
                    }
                    yield();
                }
            }
        }
    }

    Ref@ FromUrl(const string &in url) {
         UI::Texture@ texture = null;
         if (Downloader::g_textureStorage.Exists(url)) {
             @texture = cast<UI::Texture@>(Downloader::g_textureStorage[url]);
         }
         auto ref = Ref(url, texture);
         if (texture is null) {
            Downloader::AddToQueue(ref);
         }
         return ref;
    }
}
