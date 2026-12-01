const string DAILY_CHALLENGE_URL = "https://unbeaten.at/api/daily-challenge";

DailyChallenge@ g_DailyChallenge = DailyChallenge();

void UpdateDailyChallenge() {
    while (true) {
        g_DailyChallenge.Refresh();
        while (g_DailyChallenge.Loading) yield();
        sleep(g_DailyChallenge.Error.Length > 0 ? 60 * 1000 : 30 * 60 * 1000);
    }
}

class DailyChallenge {
    int MapId = -1;
    bool Loading = false;
    string Error = "";
    string LastLoggedError = "";

    void Refresh() {
        if (Loading) return;
        Loading = true;
        MapId = -1;
        Error = "";
        startnew(CoroutineFunc(RunRefresh));
    }

    void RunRefresh() {
        auto req = HttpRequest(DAILY_CHALLENGE_URL).Start().Wait();
        if (req.Req.ResponseCode() != 200 || req.Req.Error().Length > 0) {
            SetError("Could not load the daily challenge (HTTP " + req.Req.ResponseCode() + "): " + req.Req.Error());
            return;
        }

        Json::Value@ data = null;
        try {
            @data = req.Req.Json();
        } catch {
            SetError("The daily challenge returned invalid JSON: " + getExceptionInfo());
            return;
        }
        if (Json::IsNull(data) || !data.HasKey("mapId")) {
            SetError("The daily challenge returned invalid JSON or did not include a map ID.");
            return;
        }

        int mapId = data.Get("mapId", -1);
        if (mapId <= 0) {
            SetError("The daily challenge returned an invalid map ID.");
            return;
        }

        MapId = mapId;
        LastLoggedError = "";
        Loading = false;
    }

    void SetError(const string &in message) {
        Error = message;
        if (LastLoggedError != Error) warn(Error);
        LastLoggedError = Error;
        Loading = false;
    }
}
