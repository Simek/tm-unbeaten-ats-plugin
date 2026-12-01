DailyLeaderboard@ g_DailyLeaderboard = null;
bool updatingDailyLeaderboard = false;

void GetDailyLeaderboard() {
    if (g_DailyLeaderboard !is null || updatingDailyLeaderboard) return;
    updatingDailyLeaderboard = true;
    @g_DailyLeaderboard = DailyLeaderboard();
    updatingDailyLeaderboard = false;
}

int64 DailyLeaderboardDateKey(const string &in date) {
    try {
        return Time::ParseFormatString("%m/%d/%Y", date);
    } catch {
        warn("Could not parse daily leaderboard date: " + date);
        return 0;
    }
}

string DailyLeaderboardFormatDate(const int64 dateKey, const string &in date) {
    if (dateKey == 0) return date;
    return Time::FormatString("%m/%d/%Y", dateKey);
}

string DailyLeaderboardCountry(Json::Value@ player) {
    if (player is null || !player.HasKey("trophies")) return "Unknown";
    auto trophies = player["trophies"];
    if (!trophies.HasKey("zone")) return "Unknown";

    auto zone = trophies["zone"];
    while (zone !is null && zone.HasKey("parent")) {
        auto parent = zone["parent"];
        if (parent.Get("name", "") == "United Kingdom") {
            return zone.Get("name", "Unknown");
        }
        if (parent.Get("name", "") == "World") {
            return zone.Get("name", "Unknown");
        }
        if (parent.HasKey("parent")) {
            auto grandparent = parent["parent"];
            if (grandparent !is null && grandparent.Get("name", "") == "World") {
                return zone.Get("name", "Unknown");
            }
        }
        @zone = parent;
    }

    return zone is null ? "Unknown" : zone.Get("name", "Unknown");
}

class DailyLeaderboard {
    DailyLeaderboardPlayer@[] players;
    bool LoadingDone = false;
    string Error = "";

    DailyLeaderboard() {
        StartRefreshData();
    }

    void StartRefreshData() {
        LoadingDone = false;
        Error = "";
        players.RemoveRange(0, players.Length);
        startnew(CoroutineFunc(RunGetData));
    }

    void RunGetData() {
        auto req = PluginGetRequest("https://unbeaten.at/api/daily-challenge-leaderboard");
        req.Start();
        while (!req.Finished()) yield();

        if (req.ResponseCode() != 200 || req.Error().Length > 0) {
            Error = "Could not load the daily challenge leaderboard (HTTP " + req.ResponseCode() + "): " + req.Error();
            warn(Error);
            LoadingDone = true;
            return;
        }

        auto data = req.Json();
        if (data is null) {
            Error = "The daily challenge leaderboard returned invalid JSON.";
            warn(Error);
            LoadingDone = true;
            return;
        }

        dictionary grouped;
        for (int i = 0; i < data.Length; i++) {
            auto record = data[i];
            string uid = record.Get("player_id", "");
            if (uid.Length == 0) continue;

            auto apiPlayer = record["player"];
            DailyLeaderboardPlayer@ player;
            if (grouped.Exists(uid)) {
                @player = cast<DailyLeaderboardPlayer>(grouped[uid]);
                if (player.country.Length == 0) {
                    player.country = DailyLeaderboardCountry(apiPlayer);
                }
            } else {
                @player = DailyLeaderboardPlayer(
                    uid,
                    apiPlayer.Get("displayname", uid),
                    DailyLeaderboardCountry(apiPlayer)
                );
                @grouped[uid] = player;
            }

            string date = record.Get("date", "");
            int64 dateKey = DailyLeaderboardDateKey(date);
            player.recordCount++;
            if (dateKey > player.lastRecordDateKey) {
                player.lastRecordDate = DailyLeaderboardFormatDate(dateKey, date);
                player.lastRecordDateKey = dateKey;
            }
        }

        auto keys = grouped.GetKeys();
        for (uint i = 0; i < keys.Length; i++) {
            players.InsertLast(cast<DailyLeaderboardPlayer>(grouped[keys[i]]));
        }

        if (players.Length > 1) SortPlayers(0, int(players.Length) - 1);
        LoadingDone = true;
    }

    void SortPlayers(int left, int right) {
        int i = left;
        int j = right;
        DailyLeaderboardPlayer@ pivot = players[(left + right) / 2];

        while (i <= j) {
            while (ComesBefore(players[i], pivot)) i++;
            while (ComesBefore(pivot, players[j])) j--;
            if (i <= j) {
                DailyLeaderboardPlayer@ temp = players[i];
                @players[i] = players[j];
                @players[j] = temp;
                i++;
                j--;
            }
        }

        if (left < j) SortPlayers(left, j);
        if (i < right) SortPlayers(i, right);
    }

    bool ComesBefore(const DailyLeaderboardPlayer@ a, const DailyLeaderboardPlayer@ b) {
        if (a.recordCount != b.recordCount) return a.recordCount > b.recordCount;
        if (a.lastRecordDateKey != b.lastRecordDateKey) {
            if (a.lastRecordDateKey == 0) return false;
            if (b.lastRecordDateKey == 0) return true;
            return a.lastRecordDateKey < b.lastRecordDateKey;
        }
        return a.uid < b.uid;
    }

    int GetPlayerRank(const string &in uid) {
        for (uint i = 0; i < players.Length; i++) {
            if (players[i].uid == uid) return int(i) + 1;
        }
        return -1;
    }
}

class DailyLeaderboardPlayer {
    string uid;
    string name;
    string country;
    string lastRecordDate;
    int64 lastRecordDateKey = 0;
    int recordCount = 0;

    DailyLeaderboardPlayer(const string &in uid, const string &in name, const string &in country) {
        this.uid = uid;
        this.name = name;
        this.country = country;
        QueueWsidNameCache(uid);
    }

    void DrawRow(int rank) {
        UI::PushID(uid);
        bool isMedalRank = rank >= 1 && rank <= 3;
        if (rank == 1) UI::PushStyleColor(UI::Col::Text, vec4(1.0, .82, .22, 1));
        else if (rank == 2) UI::PushStyleColor(UI::Col::Text, vec4(.70, .74, .82, 1));
        else if (rank == 3) UI::PushStyleColor(UI::Col::Text, vec4(.90, .58, .36, 1));
        if (isMedalRank) UI::PushFontSize(UI::GetFontSize() * 1.1);

        UI::TableNextColumn();
        UI::Text("#" + rank);
        UI::TableNextColumn();
        UI::Text("" + recordCount);
        UI::TableNextColumn();
        UI::Text(name);
        UI::TableNextColumn();
        UI::Text(country.Length > 0 ? country : "Unknown");
        UI::TableNextColumn();
        UI::Text(lastRecordDate);
        UI::TableNextColumn();
        if (isMedalRank) {
            UI::PopFontSize();
            UI::PopStyleColor();
        }
        UI::PushStyleVar(UI::StyleVar::FramePadding, vec2(2, 0));
        if (UI::Button("TM.io")) {
            OpenBrowserURL("https://trackmania.io/#/player/" + uid + "?utm_source=unbeaten-ats-plugin");
        }
        UI::PopStyleVar();
        UI::PopID();
    }
}
