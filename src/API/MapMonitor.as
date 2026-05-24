enum UnbeatenATsAPI {
  XertroVs_API, Teggots_API
}

[Setting hidden]
UnbeatenATsAPI S_API_Choice = UnbeatenATsAPI::Teggots_API;

[SettingsTab name="API" order=0]
void RenderAPISettings() {
    if (UI::Button("Reset to default")) {
        S_API_Choice = UnbeatenATsAPI::Teggots_API;
        RefreshAPI();
    }

    UI::SetNextItemWidth(200);
    if (UI::BeginCombo("API to use as map list source", tostring(S_API_Choice))) {
        if (UI::Selectable("XertroVs API", S_API_Choice == UnbeatenATsAPI::XertroVs_API)) {
            S_API_Choice = UnbeatenATsAPI::XertroVs_API;
            RefreshAPI();
        }
        if (S_API_Choice == UnbeatenATsAPI::XertroVs_API) UI::SetItemDefaultFocus();
        if (UI::Selectable("Teggots API", S_API_Choice == UnbeatenATsAPI::Teggots_API)) {
            S_API_Choice = UnbeatenATsAPI::Teggots_API;
            RefreshAPI();
        }
        if (S_API_Choice == UnbeatenATsAPI::Teggots_API) UI::SetItemDefaultFocus();
        UI::EndCombo();
    }
    UI::Text("You should probably use Teggots API because XervoVs API is not updating unbeaten ats from the start of 2026");
    if (S_API_Choice == UnbeatenATsAPI::XertroVs_API) {
        UI::TextWrapped("\\$f60Warning: XertroVs API is fully deprecated, and most new features are missing.\nWe still try to make sure plugin works with XertroVs API, but there is almost no reason to use it.");
    }
}

void RefreshAPI() {
    startnew(MapMonitorCheckIfUserIsTrusted);
    if (g_UnbeatenATs !is null) g_UnbeatenATs.StartRefreshData();
    if (g_UnbeatenATsLeaderboard !is null) g_UnbeatenATsLeaderboard.StartRefreshData();
}

string APIChoiceToBaseURL(UnbeatenATsAPI choice) {
    if (choice == UnbeatenATsAPI::XertroVs_API) return "https://map-monitor.xk.io";
#if RELEASE
    if (choice == UnbeatenATsAPI::Teggots_API) return "https://map-monitor.teggot.name";
#else
    // if (choice == UnbeatenATsAPI::Teggots_API) return "https://map-monitor.teggot.name";
    if (choice == UnbeatenATsAPI::Teggots_API) return "http://localhost:8081";
#endif
    throw("unknown api choice: " + tostring(choice));
    return "";
}

string GetAPIBaseURL() {
    return APIChoiceToBaseURL(S_API_Choice);
}

const string MM_API_ROOT {
    get {
        return GetAPIBaseURL();
    }
}

namespace MapMonitor {
    Json::Value@ AuthMapMonitor(const string &in token) {
        auto body = Json::Object();
        body["token"] = token;
        return HttpRequest(MM_API_ROOT, "/auth/openplanet", Net::HttpMethod::Post, body).Run();
    }

    Json::Value@ GetNbPlayersForMap(const string &in mapUid) {
        return HttpRequest("/map/" + mapUid + "/nb_players/refresh").Run();
    }

    int GetNextMapByTMXTrackID(int TrackID) {
        return HttpRequest(MM_API_ROOT, "/tmx/" + TrackID + "/next").Run()["next"];
    }

    Json::Value@ GetUnbeatenATsInfo() {
        if (S_API_Choice == UnbeatenATsAPI::Teggots_API) {
            return HttpRequest(MM_API_ROOT, "/tmx/unbeaten_ats/v2").Run();
        } else {
            return HttpRequest(MM_API_ROOT, "/tmx/unbeaten_ats").Run();
        }
    }

    Json::Value@ GetUnbeatenLeaderboard() {
        return HttpRequest(MM_API_ROOT, "/tmx/unbeaten_ats/leaderboard").Run();
    }

    Json::Value@ GetUnbeatenInfoFor(int TrackID) {
        return HttpRequest(MM_API_ROOT, "/tmx/unbeaten_ats/" + TrackID).Run();
    }

    Json::Value@ GetUnbeatenInfoUrlFor(int TrackID) {
        return MM_API_ROOT + "/tmx/unbeaten_ats/" + TrackID;
    }

    Json::Value@ GetRecentlyBeatenATsInfo() {
        return HttpRequest(MM_API_ROOT, "/tmx/recently_beaten_ats").Run();
    }

    Json::Value@ GetMapsInfo(string[]@ &in uids) {
        return HttpRequest(MM_API_ROOT, "/tmx/maps_info", method: Net::HttpMethod::Post, payload: uids.ToJson()).Run();
    }

    Json::Value@ GetGrid(const string &in id) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id).Run();
    }

    Json::Value@ GetGridPlayers(const string &in id) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id + "/players").Run();
    }

    Json::Value@ GetGridUpdatedAfter(const string &in id, const int stamp) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id + "?updatedAfter=" + stamp).Run();
    }

    Json::Value@ GetGridWithMaps(const string &in id) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id + "/with-maps").Run();
    }

    Json::Value@ GetActiveGrids() {
        return HttpRequest(MM_API_ROOT, "/grids/active").Run();
    }

    Json::Value@ GetGridsBy(const string &in userId) {
        return HttpRequest(MM_API_ROOT, "/grids/expired/" + userId).Run();
    }

    Json::Value@ PublishGrid(string[]@ &in ids, const string &in name, uint size) {
        Json::Value@ payload = Json::Object();
        payload["mapIds"] = ids.ToJson();
        payload["name"] = name;
        payload["size"] = size;
        return HttpRequest(MM_API_ROOT, "/grids", method: Net::HttpMethod::Post, payload: payload).WithAuth(GetAuthToken()).Run();
    }

    Json::Value@ PostMessage(const string &in id, const string &in message) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id + "/messages", method: Net::HttpMethod::Post, payload: message).WithAuth(GetAuthToken()).Run();
    }

    Json::Value@ PingConnectedGrid(const string &in id) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id + "/ping-connected", method: Net::HttpMethod::Post).WithAuth(GetAuthToken()).Run();
    }

    Json::Value@ PingConnectedGridAndMap(const string &in id, const string &in mapUid) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id + "/ping-connected?mapUid=" + mapUid, method: Net::HttpMethod::Post).WithAuth(GetAuthToken()).Run();
    }

    Json::Value@ PingDisconnectedGrid(const string &in id) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id + "/ping-disconnected", method: Net::HttpMethod::Post).WithAuth(GetAuthToken()).Run();
    }

    Json::Value@ GridReplaceMaps(const string &in id, string[]@ &in ids) {
        return HttpRequest(MM_API_ROOT, "/grids/" + id + "/maps", method: Net::HttpMethod::Post, payload: ids.ToJson()).WithAuth(GetAuthToken()).Run();
    }

    void NotifyMapBeaten(const string &in TrackUid) {
        if (S_API_Choice != UnbeatenATsAPI::Teggots_API) return;
        HttpRequest(MM_API_ROOT, "/maps/" + TrackUid + "/notify").Start().Wait();
    }

    bool ReportMap(int TrackID, const string &in reason) {
        Json::Value@ payload = Json::Object();
        payload["reason"] = reason;
        auto req = HttpRequest(MM_API_ROOT, "/management/report_map/" + TrackID, Net::HttpMethod::Post, payload).WithAuth(GetAuthToken());
        req.Start().Wait();
        return req.Req.ResponseCode() == 200;
    }

    bool RemoveMyCommunityNote(int TrackID) {
        auto req = HttpRequest(MM_API_ROOT, "/management/report_map/" + TrackID, Net::HttpMethod::Delete).WithAuth(GetAuthToken());
        req.Start().Wait();
        return req.Req.ResponseCode() == 200;
    }

    bool AddMissingMap(int TrackID) {
        auto req = HttpRequest(MM_API_ROOT, "/management/add_missing_map/" + TrackID, Net::HttpMethod::Post).WithAuth(GetAuthToken());
        req.Start().Wait();
        return req.Req.ResponseCode() == 200;
    }

    string MapUrl(int TrackID) {
        return MM_API_ROOT + "/maps/download/" + TrackID + "?timestamp=" + Time::Now;
    }

    string MapThumbnailUrl(int TrackID) {
        return MM_API_ROOT + "/maps/"+ TrackID + "/thumbnail";
    }

    bool g_mmAuthTokenIsLoading = false;
    string g_mmAuthToken = "";

    const bool IsUserTrusted() {
        return HttpRequest(MM_API_ROOT, "/auth/is-trusted/" + NadeoServices::GetAccountID()).Run();
    }

    const string GetAuthToken() {
        if (g_mmAuthTokenIsLoading) {
            while (g_mmAuthTokenIsLoading) {
                yield();
            }
        }
        if (g_mmAuthToken != "") return g_mmAuthToken;

        g_mmAuthTokenIsLoading = true;

        trace("Getting openplanet token");
        auto tokenTask = Auth::GetToken();
        while (!tokenTask.Finished()) {
            yield();
        }
        trace("Getting map-monitor token");
        auto mmTokenRes = AuthMapMonitor(tokenTask.Token());
        g_mmAuthToken = mmTokenRes.Get("token");
        // warn("mmTokenRes.Get(\"token\") failed " + getExceptionInfo());
        g_mmAuthTokenIsLoading = false;
        return g_mmAuthToken;
    }
}
