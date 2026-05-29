namespace CrowdSource {
    const string LB_Api = "https://live-services.trackmania.nadeo.live/api/token/leaderboard/group/";
    // Hook intercepting requests done by game
    bool HookFn(CMwStack &in stack, CMwNod@ nod) {
        CNetScriptHttpRequest@ req = null;
        try {
            @req = cast<CNetScriptHttpRequest@>(stack.CurrentNod());
        } catch {
            trace("Seems like CrowdSource::HookFn got installed to wrong function: " + getExceptionInfo());
            return true;
        }
        if (req is null) return true;
        if (!req.IsCompleted) return true;
        if (req.StatusCode != 200) return true;
        if (!req.Url.StartsWith(LB_Api)) return true;

        trace("CrowdSource::HookFn got: " + req.Url);
        try {
            const string url = req.Url.SubStr(LB_Api.Length);
            
            string[]@ matches = Regex::Match(url, """^([^/]+)/map/([^/]+)/top(?:\?score=[\d]+)?""");
            if (matches.Length != 3) return true;
            if (matches[1] != "Personal_Best") return true;
            const string mapUid = matches[2];

            Json::Value@ resp = Json::Parse(req.Result);
            trace("Resp: " + req.Result);
            for (uint zoneI = 0; zoneI < resp["tops"].Length; zoneI++) {
                auto zone = resp["tops"][zoneI];
                if (zone["zoneName"] != "World") continue;
                for (uint topI = 0; topI < zone["top"].Length; topI++) {
                    auto top = zone["top"][topI];
                    if (top["position"] == 1) {
                       MapRecord(mapUid, top["score"]).NotifyMapMonitor();
                       return true;
                    }
                }
            }

        } catch {
            trace("CrowdSource::HookFn logic failed: " + getExceptionInfo());
        }
        return true;
    }

    bool g_installed = false;

    void InstallHook() {
        if (g_installed) return;
        try {
            Dev::InterceptProc("CNetScriptHttpManager", "Destroy", HookFn);
            g_installed = true;
            trace("LBHook was installed");
        } catch {
            warn("Failed to install http request hook: " + getExceptionInfo());
        }
    }

    void UninstallHook() {
        if (!g_installed) return;
        try {
            Dev::ResetInterceptProc("CNetScriptHttpManager", "Destroy");
            g_installed = false;
            trace("LBHook was uninstalled");
        } catch {
            warn("Failed to uninstall http request hook: " + getExceptionInfo());
        }
    }
}
