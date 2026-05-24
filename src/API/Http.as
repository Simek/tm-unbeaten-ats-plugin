Json::Value@ FetchLiveEndpoint(const string &in route) {
    NadeoServices::AddAudience("NadeoLiveServices");
    while (!NadeoServices::IsAuthenticated("NadeoLiveServices")) yield();

    trace("[FetchLiveEndpoint] Requesting: " + route);
    auto req = NadeoServices::Get("NadeoLiveServices", route);
    req.Start();
    while(!req.Finished()) { yield(); }
    return Json::Parse(req.String());
}

Json::Value@ FetchClubEndpoint(const string &in route) {
    NadeoServices::AddAudience("NadeoLiveServices");
    while (!NadeoServices::IsAuthenticated("NadeoLiveServices")) yield();

    trace("[FetchLiveEndpoint] Requesting: " + route);
    auto req = NadeoServices::Get("NadeoLiveServices", route);
    req.Start();
    while(!req.Finished()) { yield(); }
    return Json::Parse(req.String());
}

Json::Value@ CallLiveApiPath(const string &in path) {
    AssertGoodPath(path);
    return FetchLiveEndpoint(NadeoServices::BaseURLLive() + path);
}

Json::Value@ CallCompApiPath(const string &in path) {
    AssertGoodPath(path);
    return FetchClubEndpoint(NadeoServices::BaseURLMeet() + path);
}

Json::Value@ CallClubApiPath(const string &in path) {
    AssertGoodPath(path);
    return FetchClubEndpoint(NadeoServices::BaseURLMeet() + path);
}

class HttpRequest {
    Net::HttpRequest@ Req;

    HttpRequest(Net::HttpRequest@ &in req) {
        @Req = req;
    }

    HttpRequest(const string &in baseUrl, const string &in path, const Net::HttpMethod &in method = Net::HttpMethod::Get, const Json::Value@ &in payload = null) {
        AssertGoodPath(path);
        Init(baseUrl + path, method, payload);
    }

    HttpRequest(const string &in url, const Net::HttpMethod &in method = Net::HttpMethod::Get, const Json::Value@ &in payload = null) {
        Init(url, method, payload);
    }

    void Init(const string &in url, const Net::HttpMethod &in method = Net::HttpMethod::Get, const Json::Value@ &in payload = null) {
        auto req = Net::HttpRequest();
        req.Url = url;
        req.Headers["User-Agent"] = "UnbeatenATs/Openplanet-Plugin/contact=@teggot/contact=teggot@proton.me";
        req.Method = method;
        if (payload !is null) {
            req.Headers["Content-Type"] = "application/json";
            req.Body = Json::Write(payload);
        }
        @Req = req;
    }

    HttpRequest@ WithAuth(const string &in bearerAuth) {
        Req.Headers["Authorization"] = "Bearer " + bearerAuth;
        return this;
    }

    HttpRequest@ Start() {
#if !RELEASE
        trace("[HttpRequest::Start] Requesting: " + tostring(Req.Method) + " " + Req.Url);
#endif
        Req.Start();
        return this;
    }

    HttpRequest@ Wait() {
        while(!Req.Finished()) { yield(); }
        return this;
    }

    Json::Value@ Run() {
        Start().Wait();
        if (Req.ResponseCode() >= 400) {
           warn(Req.Url + " failed with: " + Req.ResponseCode() + " " + Req.Error());
        }
        return Json::Parse(Req.String());
    }
}

// Ensure we aren't calling a bad path
void AssertGoodPath(string &in path) {
    if (path.Length <= 0 || !path.StartsWith("/")) {
        throw("API Paths should start with '/'!");
    }
}

// Length and offset get params helper
const string LengthAndOffset(uint length, uint offset) {
    return "length=" + length + "&offset=" + offset;
}

Net::HttpRequest@ PluginRequest(const string &in url) {
    auto r = Net::HttpRequest();
    r.Url = url;
    r.Headers["User-Agent"] = "TM_Plugin:" + Meta::ExecutingPlugin().Name + " / contact=@XertroV,m@xk.io / client_version=" + Meta::ExecutingPlugin().Version;
    return r;
}

Net::HttpRequest@ PluginPostRequest(const string &in url) {
    auto r = PluginRequest(url);
    r.Method = Net::HttpMethod::Post;
    return r;
}

Net::HttpRequest@ PluginGetRequest(const string &in url) {
    auto r = PluginRequest(url);
    r.Method = Net::HttpMethod::Get;
    return r;
}
