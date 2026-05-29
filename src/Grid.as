namespace GridMode {
    [Setting category="UI" name="Use compact small grid" description="Hides timer and buttons in small grid when f3 is not enabled"]
    bool S_hideSmallGridInfo = false;

    [Setting category="UI" name="Hide grids with HUD off" description="Whenever you disable HUD, all grids will be hidden too"]
    bool S_hideGridsWithHUDOff = true;

    [Setting hidden]
    int S_chatHeight = 300;

    [Setting hidden]
    string S_currentGridId = "";

    Grid@ g_currentGrid = null;

    bool g_fullGridShow = true;

    bool g_showPreviews = true;
    bool g_showPlayersWindow = false;

    bool g_defaultSizeNotificationSent = false;

    [Setting hidden]
    vec4 S_fullGridWindow = vec4(100, 100, 600, 600);
    [Setting hidden]
    vec4 S_smallGridWindow = vec4(700, 100, 600, 600);

    [Setting hidden]
    bool S_showChat = true;

    [Setting hidden]
    vec4 S_chatWindow = vec4(100, 700, 400, 300);

    bool g_rerollMode = false;

    const string[] LETTERS = {"A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W"};

    string MapCoordinates(uint col, uint row) {
        return LETTERS[col] + (row + 1);
    }

    dictionary g_previewsUid = {};
    dictionary g_newRecords = {};
    dictionary g_playerCount = {};

    GridMode::Grid@[] Grids = {};
    int g_GridsListLastRefresh = 0;
    bool g_GridsListIsLoading = false;

    GridMode::Grid@[] MyGrids = {};
    int g_MyGridsListLastRefresh = 0;
    bool g_MyGridsListIsLoading = false;

    void LoadActiveGrids() {
        if (g_GridsListIsLoading) return;
        g_GridsListIsLoading = true;
        startnew(CoroutineFunc(DoLoadActiveGrids));
    }

    void MapBeaten(const string &in MapUid) {
        if (g_currentGrid !is null) {
            startnew(CoroutineFuncUserdataString(g_currentGrid.OnMapBeaten), MapUid);
        }
    }

    void DoLoadActiveGrids() {
        auto res = MapMonitor::GetActiveGrids();
        // trace(Json::Write(res));
        if (!Json::IsNull(res)) {
            Grids = {};
            for (uint i = 0; i < res.Length; i++) {
                auto grid = GridMode::GridFromJson(res[i]["grid"]);
                if (grid is null) continue;
                Grids.InsertLast(grid);
                g_playerCount[grid.Id] = int(res[i]["playersCount"]);
            }
        }
        g_GridsListIsLoading = false;
        g_GridsListLastRefresh = Time::Now;
    }

    void LoadMyGrids() {
        if (g_MyGridsListIsLoading) return;
        g_MyGridsListIsLoading = true;
        startnew(CoroutineFunc(DoLoadMyGrids));
    }

    void DoLoadMyGrids() {
        auto res = MapMonitor::GetGridsBy(g_currentUserUid);
        // trace(Json::Write(res));
        if (!Json::IsNull(res)) {
            MyGrids = {};
            for (uint i = 0; i < res.Length; i++) {
                auto grid = GridMode::GridFromJson(res[i]);
                if (grid is null) continue;
                MyGrids.InsertLast(grid);
            }
        }
        g_MyGridsListIsLoading = false;
        g_MyGridsListLastRefresh = Time::Now;
    }

    Grid@ FetchGrid(const string &in uid) {
        try {
            const auto res = MapMonitor::GetGridWithMaps(uid);
            // trace("MapMonitor::GetGrid " + Json::Write(res));
            if (Json::IsNull(res)) {
                return null;
            }

            const auto gridJ = res["grid"];
            const auto mapsJ = res["maps"];

            LoadMapsInfo(mapsJ);
            return GridFromJson(gridJ);
        } catch {
           warn("FetchGrid err: " + getExceptionInfo());
        }
        return null;
    }

    Grid@ GridFromJson(Json::Value@ &in gridJ) {
        if (Json::IsNull(gridJ)) return null;
        string[] maps = {};
        for (uint i = 0; i < gridJ["mapUids"].Length; i++) {
            maps.InsertLast(gridJ["mapUids"][i]);
        }
        const auto grid = Grid(maps, gridJ["size"]);
        grid.PopulateGridData(gridJ);
        return grid;
    }

    void RestoreGrid() {
        if (S_currentGridId == "") return;
        while (g_UnbeatenATs is null) sleep(250);
        if (S_currentGridId == "") return;
        auto grid = FetchGrid(S_currentGridId);
        if (grid !is null) {
            grid.Open();
            LoadActiveGrids();
            grid.LoadPlayers();
        } else {
            NotifyError("Failed to restore previous grid");
            warn("Failed to restore previous grid " + S_currentGridId);
            S_currentGridId = "";
        }
    }

    void UpdateGridModeLoop() {
        while (true) {
            if (g_currentGrid !is null) {
                g_currentGrid.TryUpdate();
            }
            if (Time::Now - g_GridsListLastRefresh > 10000) {
                LoadActiveGrids();
            }
            if (Time::Now - g_MyGridsListLastRefresh > 30000) {
                LoadMyGrids();
            }
            sleep(250);
        }
    }

    namespace Colors {
        const vec4 RED = vec4(.7, .2, .2, .9);
        const vec4 BLACK = vec4(.1, .1, .1, 1);
        const vec4 TEAL = vec4(.024, .58, .58, .9);
        const vec4 GRID_BG = vec4(.2, .2, .2, .9);
        const vec4 CHAT_BG = vec4(0, 0, 0, .9);
        const vec4 CELL_BG_DEFAULT = vec4(.1, .1, .1, .5);
        const vec4 CELL_BG_HOVERED = vec4(.5, .5, .5, .7);
        const vec4 SELECTED_CELL = vec4(.7, .7, .7, 1);
        const vec4 BEATEN_OVERLAY = vec4(.2, .7, .1, .5);
        const vec4 UNWATCHED_WR_DOT = vec4(1, .8, 0, .8);
    }

    void LoadMapsInfo(Json::Value@ &in mapsJ) {
        if (Json::IsNull(mapsJ)) {
            warn("LoadMapsInfo: mapsJ is null");
            return;
        }
        try {
            auto tracksJ = mapsJ['tracks'];
            auto keysJ = mapsJ['keys'];
            dictionary keys = {};
            for (uint i = 0; i < keysJ.Length; i++) {
                keys[keysJ[i]] = i;
            }
            for (uint i = 0; i < tracksJ.Length; i++) {
                GetOrCreateMap(RawRow(tracksJ[i], keys));
            }
        } catch {
            warn("LoadMapsInfo err: " + getExceptionInfo());
        }
    }

    class Message {
        int Id;
        string AuthorUid;
        string Message;
        int Timestamp;
        Message(int id, const string &in authorUid, const string &in message, int timestamp) {
            Id = id;
            AuthorUid = authorUid;
            Message = message;
            Timestamp = timestamp;
        }

        string get_AuthorDisplayName() const {
            return GetDisplayNameForWsid(AuthorUid);
        }
    }

    class DoubleClick {
        int lastClickedTimestamp = -1;
        int lastClickedTarget = -1;

        bool IsDoubleClicked(int ix) {
            if (UI::IsMouseClicked(UI::MouseButton::Left)) {
                if (lastClickedTarget == ix && Time::Now - lastClickedTimestamp < 200) {
                    lastClickedTarget = -1;
                    lastClickedTimestamp = -1;
                    return true;
                }
                lastClickedTarget = ix;
                lastClickedTimestamp = Time::Now;
            }
            return false;
        }

    }

    class Grid {
        uint Size;
        string[] Grid;
        string Id = "";
        string Name = "";
        string AuthorUid = "";

        int CreatedTimestamp = -1;
        int UpdatedTimestamp = -1;

        int LastRefresh = -1;
        bool RefreshInProgress = false;

        int GridLastRefresh = -1;
        bool GridRefreshInProgress = false;

        bool IsPublishing = false;

        int LastPingTimestamp = 0;

        int PlayersLastRefresh = 0;
        bool PlayersInProgress = false;

        uint OpenedAt;

        DoubleClick@ fullGridDC = DoubleClick();
        DoubleClick@ smallGridDC = DoubleClick();

        Message@[] Messages = {};
        bool newMessages = false;

        string[] Players = {};
        dictionary g_mapPlayers = {};

        int RerollingIdx = -1;

        Grid(string[] &in grid, uint sz) {
            Grid = grid;
            Size = uint(sz);
            LastRefresh = Time::Now;
            OpenedAt = Time::Stamp;
        }

        string get_AuthorDisplayName() const {
            return GetDisplayNameForWsid(AuthorUid);
        }

        void Open() {
            if (g_currentGrid !is null && g_currentGrid.Id != Id) {
                g_currentGrid.Leave();
            }

            @g_currentGrid = this;
            S_currentGridId = this.Id;
            g_fullGridShow = true;
            for (uint i = 0; i < Grid.Length; i++) {
                const auto uid = Grid[i];
                if (g_previewsUid.Exists(uid)) continue;
                if (!g_MapDB.Exists(uid)) return;
                UnbeatenATMap@ map = cast<UnbeatenATMap@>(g_MapDB[uid]);
                if (map is null) continue;

                g_previewsUid[uid] = @Image::FromUrl(MapMonitor::MapThumbnailUrl(map.TrackID));
            }
        }

        bool IsPublished() const {
             return Id != "";
        }

        void Publish() {
            if (IsPublished()) return;
            IsPublishing = true;
            startnew(CoroutineFunc(DoPublish));
        }

        void OnMapBeaten(const string &in MapUid) {
            if (Grid.Find(MapUid) == -1) return;
            for (int i = 0; i < 3; i++) {
                RefreshInProgress = true;
                DoRefreshMaps();
                yield(1000);
            }
        }

        void DoPublish() {
            try {
                const auto gridJ = MapMonitor::PublishGrid(Grid, Name, Size);
                if (Json::IsNull(gridJ)) {
                    NotifyError("Failed to publish grid");
                } else {
                    PopulateGridData(gridJ);
                    Open();
                    LoadActiveGrids();
                    LoadMyGrids();
                }
            } catch {
                warn("DoPublish err: " + getExceptionInfo());
            }
            IsPublishing = false;

            g_GridsListIsLoading = true;
            startnew(CoroutineFunc(DoLoadActiveGrids));
        }

        void LoadPlayers() {
            PlayersInProgress = true;
            startnew(CoroutineFunc(DoLoadPlayers));
        }

        void DoLoadPlayers() {
            try {
                auto res = MapMonitor::GetGridPlayers(Id);
                if (!Json::IsNull(res)) {
                    for (uint i = 0; i < Grid.Length; i++) {
                        if (!g_mapPlayers.Exists(Grid[i])) {
                            string[] players = {};
                            g_mapPlayers[Grid[i]] = players;
                        } else {
                            string[]@ players = cast<string[]@>(g_mapPlayers[Grid[i]]);
                            players.RemoveRange(0, players.Length);
                        }
                    }
                    Players.RemoveRange(0, Players.Length);
                    for (uint i = 0; i < res.Length; i++) {
                        QueueWsidNameCache(res[i][0]);
                        Players.InsertLast(string(res[i][0]));
                        auto mapUidJ = res[i][1];
                        if (Json::IsNull(mapUidJ)) continue;
                        string[]@ players = cast<string[]@>(g_mapPlayers[string(mapUidJ)]);
                        players.InsertLast(res[i][0]);
                    }
                }
            } catch {
                warn("DoLoadPlayers err: " + getExceptionInfo());
            }
            PlayersInProgress = false;
            PlayersLastRefresh = Time::Now;
        }

        void PopulateGridData(Json::Value@ &in gridJ) {
            string[] maps = {};
            for (uint i = 0; i < gridJ["mapUids"].Length; i++) {
                const auto newUid = string(gridJ["mapUids"][i]);
                maps.InsertLast(newUid);
                if (Grid.Length > i && Grid[i] != newUid) {
                    const auto row = uint(i / Size);
                    const auto col = uint(i % Size);
                    if (!g_MapDB.Exists(Grid[i])) continue;
                    if (!g_MapDB.Exists(newUid)) continue;
                    UnbeatenATMap@ oldMap = cast<UnbeatenATMap@>(g_MapDB[Grid[i]]);
                    UnbeatenATMap@ newMap = cast<UnbeatenATMap@>(g_MapDB[newUid]);

                    NotifyMapRerolled(MapCoordinates(col: col, row: row), oldMap, newMap);
                    g_previewsUid[newMap.TrackUID] = @Image::FromUrl(MapMonitor::MapThumbnailUrl(newMap.TrackID));
                }
            }
            Grid = maps;
            Id = gridJ["uuid"];
            Name = gridJ["name"];
            AuthorUid = gridJ["authorUid"];
            QueueWsidNameCache(AuthorUid);
            CreatedTimestamp = gridJ["createdAt"];
            UpdatedTimestamp = gridJ["updatedAt"];
            int lastId = -1;
            if (Messages.Length > 0) lastId = Messages[Messages.Length - 1].Id;
            for (int i = gridJ["chatLog"].Length - 1; i >= 0; i--) {
                const auto messageJ = gridJ["chatLog"][i];
                if (int(messageJ["id"]) <= lastId) continue;
                auto msg = Message(
                    messageJ["id"],
                    messageJ["author"],
                    messageJ["message"],
                    messageJ["timestamp"]
                );
                Messages.InsertLast(msg);
                if (!newMessages && msg.Timestamp > OpenedAt) {
                    newMessages = true;
                }
            }
            if (Messages.Length > 100) {
                Messages.RemoveRange(0, Messages.Length - 100);
            }
        }

        void FetchUnknownMaps() {
            string[] unknown = {};
            for (uint i = 0; i < Grid.Length; i++) {
                if (!g_MapDB.Exists(Grid[i])) {
                    unknown.InsertLast(Grid[i]);
                }
            }
            if (unknown.Length == 0) return;
            LoadMapsInfo(MapMonitor::GetMapsInfo(unknown));
        }

        void TryUpdate() {
            if (!RefreshInProgress && Time::Now - LastRefresh > 10000) {
                RefreshMaps();
            }

            if (IsPublished() && !(LastPingTimestamp > Time::Now - 5000)) {
                startnew(CoroutineFunc(PingConnected));
                LastPingTimestamp = Time::Now;
            }

            if (IsPublished() && !GridRefreshInProgress && Time::Now - GridLastRefresh > 1000) {
                GridRefreshInProgress = true;
                startnew(CoroutineFunc(RefreshGrid));
            }

            if (IsPublished() && !PlayersInProgress && Time::Now - PlayersLastRefresh > 10000) {
                LoadPlayers();
            }
        }

        void PingConnected() {
            if (g_currentMapUid != "" && Grid.Find(g_currentMapUid) != -1) {
                MapMonitor::PingConnectedGridAndMap(Id, g_currentMapUid);
            } else {
                MapMonitor::PingConnectedGrid(Id);
            }
        }

        void PingDisconnected() {
            MapMonitor::PingDisconnectedGrid(Id);
        }

        void NotifyMapBeaten(const string &in msg) {
            UI::ShowNotification(Meta::ExecutingPlugin().Name, msg, vec4(.3, .5, .2, 1), 10000);
        }

        void NotifyMapRerolled(const string &in coords, UnbeatenATMap@ oldMap, UnbeatenATMap@ newMap) {
            UI::ShowNotification(
                Meta::ExecutingPlugin().Name,
                "Map \\$ddd[\\$0f0" + coords + "\\$ddd]\\$fff " + oldMap.Track_Name + " \\$aaawas replaced with\\$fff " + newMap.Track_Name,
                vec4(.3, .5, .8, 1),
                10000
            );
        }

        void DoSendMessage(const string &in msg) {
             MapMonitor::PostMessage(Id, msg);
             GridRefreshInProgress = true;
             RefreshGrid();
        }

        void RefreshMaps() {
            if (RefreshInProgress) return;
            RefreshInProgress = true;
            startnew(CoroutineFunc(DoRefreshMaps));
        }

        void DoRefreshMaps() {
            string[] ids = {};
            for (uint i = 0; i < Grid.Length; i++) {
                ids.InsertLast(Grid[i]);
            }
            try {
                auto now = Time::Now;
                const auto res = MapMonitor::GetMapsInfo(ids);
                if (Json::IsNull(res)) {
                    warn("DoRefreshMaps: failed to load MapsInfo");
                } else {
                    const auto rowsJ = res["tracks"];
                    const auto keysJ = res["keys"];
                    dictionary keys = {};
                    for (uint i = 0; i < keysJ.Length; i++) {
                        keys[keysJ[i]] = i;
                    }
                    for (uint i = 0; i < rowsJ.Length; i++) {
                        const auto rawRow = RawRow(rowsJ[i], keys);
                        const string uid = rawRow.GetData('TrackUID');
                        bool wasBeaten = false;
                        if (g_MapDB.Exists(uid)) {
                            UnbeatenATMap@ map = cast<UnbeatenATMap@>(g_MapDB[uid]);
                            wasBeaten = map.IsBeaten;
                        }
                        auto map = GetOrCreateMap(rawRow);
                        if (map.IsBeaten && !wasBeaten) {
                            g_newRecords[map.TrackUID] = true;
                            for (uint j = 0; j < Grid.Length; j++) {
                                if (Grid[j] != map.TrackUID) continue;

                                const auto row = uint(j / Size);
                                const auto col = uint(j % Size);

                                NotifyMapBeaten("Map \\$ddd[\\$128" + MapCoordinates(col: col, row: row) + "\\$ddd]\\$fff " + map.Track_Name + " got beaten by " + map.ATBeatenUserDisplayName);
                                break;
                            }
                        }
                    }
                }
            } catch {
               warn("DoRefreshMaps err: " + getExceptionInfo());
            }
            LastRefresh = Time::Now;
            RefreshInProgress = false;
        }

        void RefreshGrid() {
            try {
                auto now = Time::Now;
                const auto gridJ = MapMonitor::GetGridUpdatedAfter(Id, UpdatedTimestamp + 1);
                // trace("MapMonitor::GetGridUpdatedAfter: " + Json::Write(gridJ));
                if (!Json::IsNull(gridJ)) {
                    PopulateGridData(gridJ);
                    startnew(CoroutineFunc(FetchUnknownMaps));
                }
                // trace("GetGridUpdatedAfter took: " + (float(Time::Now - now) / 1000) + "s");
            } catch {
               warn("RefreshGrid err: " + getExceptionInfo());
            }
            GridLastRefresh = Time::Now;
            GridRefreshInProgress = false;
        }

        void Leave() {
            @g_currentGrid = null;
            S_currentGridId = "";
            if (IsPublished()) {
                startnew(CoroutineFunc(PingDisconnected));
            }
        }

        string TruncatedText(string &in text, float size) {
            if (UI::MeasureString(text).x > size) {
                while (UI::MeasureString(text + "...").x > size) {
                    text = text.SubStr(0, text.Length - 3);
                }
                text += "\\$777...";
            }
            return text;
        }

        void RerollMap() {
            for (int retry = 0; retry < 20; retry++) {
                auto ix = Math::Rand(0, g_UnbeatenATs.filteredMaps.Length);
                UnbeatenATMap@ newMap = g_UnbeatenATs.filteredMaps[ix];
                if (Grid.Find(newMap.TrackUID) >= 0) continue;

                try {
                    if (IsPublished()) {
                        string[] maps = {};
                        for (uint i = 0; i < Grid.Length; i++) maps.InsertLast(Grid[i]);

                        maps[RerollingIdx] = newMap.TrackUID;

                        const auto gridJ = MapMonitor::GridReplaceMaps(Id, maps);

                        RefreshMaps();
                        startnew(CoroutineFunc(PingConnected));
                        RerollingIdx = -1;
                        return;
                    } else {
                        Grid[RerollingIdx] = newMap.TrackUID;
                        RerollingIdx = -1;
                        return;
                    }
                } catch {
                    NotifyError("Something went wrong during map reroll");
                    RerollingIdx = -1;
                    return;
                }
            }
            NotifyError("Failed to reroll map; it seems like mappool is too little.");
        }

        void Render() {
            Draw(isFullGrid: true);
            Draw(isFullGrid: false);
            DrawChat();
            DrawPlayers();
        }

        void Draw(bool isFullGrid) {
            if (isFullGrid && !g_fullGridShow) {
                g_rerollMode = false;
                return;
            }
            if (!isFullGrid && !IsPublished()) return;

            if (!g_defaultSizeNotificationSent && (S_fullGridWindow == vec4(100, 100, 600, 600) || S_smallGridWindow == vec4(700, 100, 600, 600) || S_chatWindow == vec4(100, 700, 400, 300))) {
                NotifyWarning(Icons::ExclamationTriangle + " Grid and chat windows have default size and position! Please adjust how you see fit and position and size will be stored for next time.");
                g_defaultSizeNotificationSent = true;
            }
    
            int windowFlags = UI::WindowFlags::NoCollapse;
            if (isFullGrid) {
                UI::SetNextWindowPos(uint(S_fullGridWindow.x), uint(S_fullGridWindow.y));
                UI::SetNextWindowSize(uint(S_fullGridWindow.z), uint(S_fullGridWindow.w));
            } else {
                UI::SetNextWindowPos(uint(S_smallGridWindow.x), uint(S_smallGridWindow.y));
                UI::SetNextWindowSize(uint(S_smallGridWindow.z), uint(S_smallGridWindow.w));
                windowFlags |= UI::WindowFlags::NoBackground | UI::WindowFlags::NoTitleBar;
            }
            vec2 GridPosition;
            vec2 GridSize;
            bool gridRendered = false;
            const string mainWindowLabel = IsPublished() ? "Grid: " + Name + " by " + AuthorDisplayName: "New grid (unpublished)";
            UI::SetNextWindowSizeConstraints(100, 100, 2000, 2000);
            if (isFullGrid) {
                gridRendered = UI::Begin((g_rerollMode ? "[ REROLLING ] " : "") + mainWindowLabel + "##fullGrid", g_fullGridShow, windowFlags);
            } else {
                gridRendered = UI::Begin(mainWindowLabel + "##smallGrid", windowFlags);
            }
            uint beatenMaps = 0;
            if (gridRendered) {
                const auto windowPos = UI::GetWindowPos() + vec2(0, 24);
                const auto pos = UI::GetWindowPos() + vec2(0, 24);
                const auto sz = UI::GetWindowSize() - vec2(0, 24);
                const auto padding = sz / 200;
                GridPosition = UI::GetWindowPos();
                GridSize = UI::GetWindowSize();
                bool isHovering = UI::IsMouseHoveringRect(pos, pos + sz);
                if (isFullGrid) {
                    S_fullGridWindow = vec4(UI::GetWindowPos(), UI::GetWindowSize()) / UI::GetScale();
                } else {
                    S_smallGridWindow = vec4(UI::GetWindowPos(), UI::GetWindowSize()) / UI::GetScale();
                }
                const auto cellSz = vec2(uint(sz.x / Size - padding.x), uint(sz.y / Size - padding.y));
                auto drawList = UI::GetWindowDrawList();
                drawList.AddRectFilled(vec4(pos, cellSz * Size + padding * (Size + 1)), g_rerollMode && isFullGrid ? Colors::TEAL : Colors::GRID_BG);
                for (uint row = 0; row < Size; row++) {
                    for (uint col = 0; col < Size; col++) {
                        const auto idx = row * Size + col;
                        const auto cellPos = vec2(padding.x + pos.x + (cellSz.x + padding.x) * col, padding.y + pos.y + (cellSz.y + padding.y) * row);
                        const auto cellRect = vec4(
                            cellPos.x, cellPos.y,
                            cellSz.x, cellSz.y
                        );
                        const auto isCellHovered = UI::IsMouseHoveringRect(cellRect.xy, cellPos + cellRect.zw);
                        const auto cellDefaultColor = isCellHovered ? Colors::CELL_BG_HOVERED : Colors::CELL_BG_DEFAULT;

                        if (idx >= Grid.Length) {
                            drawList.AddRectFilled(cellRect, cellDefaultColor);

                            drawList.AddLine(cellPos, cellPos + cellSz, Colors::RED);
                            drawList.AddLine(cellPos + vec2(cellSz.x, 0), cellPos + vec2(0, cellSz.y), Colors::RED);
                            continue;
                        }
                        const auto mapUid = Grid[idx];

                        if (g_currentMapUid == mapUid || isCellHovered) {
                            drawList.AddRect(cellRect, Colors::SELECTED_CELL, thickness: isFullGrid ? 10 : 5);
                        }

                        if (RerollingIdx == idx) {
                            trace(RerollingIdx);
                            continue;
                        }

                        if (!g_MapDB.Exists(mapUid)) continue;
                        UnbeatenATMap@ map = cast<UnbeatenATMap@>(g_MapDB[mapUid]);

                        if ((isFullGrid || isCellHovered) && g_previewsUid.Exists(Grid[idx])) {
                            const auto image = cast<Image::Ref@>(g_previewsUid[Grid[idx]]);
                            if (image.Texture !is null) {
                                drawList.AddImage(image.Texture, cellPos, cellSz);
                            } else {
                                drawList.AddRectFilled(cellRect, cellDefaultColor);
                            }
                        } else {
                            drawList.AddRectFilled(cellRect, cellDefaultColor);
                        }

                        if (map.IsBeaten) {
                            drawList.AddRectFilled(
                                cellRect,
                                Colors::BEATEN_OVERLAY
                            );
                            beatenMaps += 1;
                        }

                        bool unwatchedRecord = false; 
                        if (g_newRecords.Exists(map.TrackUID)) unwatchedRecord = bool(g_newRecords[map.TrackUID]);

                        if (unwatchedRecord) {
                            drawList.AddCircleFilled(
                                cellPos + vec2(cellSz.x - 10, 10),
                                5,
                                Colors::UNWATCHED_WR_DOT
                            );
                        }

                        if (isFullGrid) {
                            const auto coords = MapCoordinates(col: col, row: row);
                            drawList.AddRectFilled(vec4(cellPos, UI::MeasureString(coords, size: 20) + vec2(10, 4)), Colors::BLACK);
                            drawList.AddText(cellPos + vec2(2, 0), vec4(1), coords, size: 25);
                        } else {
                            if (row == 0 && col == 0) {
                                drawList.AddText(cellPos + vec2(2, 0), vec4(1), "A1");
                            } else if (row == 0) {
                                drawList.AddText(cellPos + vec2(2, 0), vec4(1), LETTERS[col]);
                            } else if (col == 0) {
                                drawList.AddText(cellPos + vec2(2, 0), vec4(1), tostring(row + 1));
                            }
                        }

                        if (isCellHovered) {
                            UI::SetNextWindowSize(350, 0, UI::Cond::Always);
                            UI::BeginTooltip();

                            UI::PushStyleVar(UI::StyleVar::ItemSpacing, vec2(0, 0));
                            const auto savedPos = UI::GetCursorPos();
                            {
                                const auto coordinates = MapCoordinates(col: col, row: row);
                                UI::PushFontSize(UI::GetFontSize() * 2);
                                const auto coordinatesSz = UI::MeasureString(coordinates);
                                UI::SetCursorPos(vec2(350 - coordinatesSz.x - 20, savedPos.y + 5));
                                UI::Text(coordinates);
                                UI::PopFontSize();
                            }
                            UI::SetCursorPos(savedPos);

                            UI::AlignTextToFramePadding();

                            UI::PushFontSize(UI::GetFontSize() * 1.2);
                            UI::Text(TruncatedText(map.Track_Name, 280));
                            UI::PopFontSize();
                            UI::AlignTextToFramePadding();
                            UI::Text("\\$777by " + TruncatedText(map.AuthorDisplayName, 250));
                            UI::PopStyleVar();

                            UI::Separator();
                            if (map.IsBeaten) {
                                if (unwatchedRecord) {
                                    UI::Text("\\$cc1" + Icons::ExclamationTriangle + "You didnt watch wr yet");
                                }
                                UI::Text("\\$1f1" + Icons::Check + "Claimed by:");
                                UI::SameLine();
                                UI::Text("\\$1f1" + TruncatedText(map.ATBeatenUserDisplayName, 350 - UI::GetCursorPos().x - 20));
                            }

                            const int LabelWidth = 120;

                            UI::FieldName("\\$777TMX:", LabelWidth);
                            UI::Text(tostring(map.TrackID));

                            if (map.UploadedTimestamp != 0) {
                                UI::FieldName("\\$777Uploaded on:", LabelWidth);
                                auto diff = Math::Ceil((Time::Stamp - map.UploadedTimestamp) / 60 / 60 / 24) ;
                                UI::Text(Time::FormatString("%Y-%m-%d", map.UploadedTimestamp) + " \\$777(~" + diff + " days ago)");
                            }

                            UI::FieldName("\\$777Tags:", LabelWidth);
                            UI::Text(TruncatedText(map.TagNames, 200));
                            
                            UI::FieldName("\\$777AT:", LabelWidth);
                            map.DrawATTime(showButton: false);

                            UI::FieldName("\\$777WR:", LabelWidth);
                            if (map.WR > 0) {
                                if (map.WR < map.AuthorTime) {
                                    UI::Text(Time::Format(map.WR) + " \\$1f1("+Time::Format(map.WR - map.AuthorTime)+")");
                                } else {
                                    UI::Text(Time::Format(map.WR) + " \\$f20(+"+Time::Format(map.WR - map.AuthorTime)+")");
                                }
                            } else {
                                UI::Text("\\$777--");
                            }

                            UI::FieldName("\\$777Total Players:", LabelWidth);
                            if (map.NbPlayers == -1) {
                                UI::Text("\\$777(?)");
                            } else {
                                UI::Text(tostring(map.NbPlayers));
                            }

                            if (g_mapPlayers.Exists(mapUid)) {
                                const string[]@ players = cast<string[]@>(g_mapPlayers[mapUid]);
                                if (players.Length > 0) {
                                    UI::FieldName("\\$777Active Players #:", LabelWidth);
                                    UI::Text(tostring(players.Length));

                                    UI::FieldName("\\$777Active Players:", LabelWidth);
                                    if (players.Length == 0) {
                                        UI::Text("-");
                                    } else {
                                        
                                        string label = "";
                                        for (uint i = 0; i < players.Length; i++) {
                                            if (i > 0) label += ", ";
                                            label += GetDisplayNameForWsid(players[i]);
                                            if (UI::MeasureString(label).x > 200) break;
                                        }
                                        UI::Text(TruncatedText(label, 200));
                                    }
                                }
                            }

                            if (map.Reported.Length > 0) {
                                UI::Separator();
                                string msg = "\\$f60" + Icons::ExclamationTriangle + " This map has community notes:";
                                for (uint j = 0; j < map.Reported.Length; j++) {
                                    const ReportedData@ rep = map.Reported[j];
                                    msg += "\n" + GetDisplayNameForWsid(rep.ReportedBy);
                                    if (rep.Reason == "") msg += ": <no reason>";
                                    else msg += ": \"" + rep.Reason + "\"";
                                }
                                UI::TextWrapped(msg);
                            }
                            UI::Separator();

                            UI::AlignTextToFramePadding();
                            UI::Text(Icons::Kenney::MouseLeftButton + "Double LMB click to open map");
                            UI::AlignTextToFramePadding();
                            UI::Text(Icons::Kenney::MouseRightButton + "RMB click to show map info");

                            // UI::Text("\\$ddd[\\$791" +  + "\\$ddd]\\$fff " );
                            // UI::Text("By " + map.AuthorDisplayName);
                            // UI::AlignTextToFramePadding();
                            // UI::Text("AT: ");
                            // UI::SameLine();
                            // map.DrawATTime(showButton: false);
                            // if (map.WR > 0)
                            //     UI::Text("WR: " + Time::Format(map.WR) + " (+"+Time::Format(map.WR - map.AuthorTime)+")");
                            // else
                            //     UI::Text("WR: --");
                            // if (map.NbPlayers == -1) {
                            //     UI::Text("# Players: unknown (?)");
                            //     AddSimpleTooltip("Server refreshes player count only every so often and for some maps it's not even available", 600);
                            // } else {
                            //     UI::Text("# Players: " + map.NbPlayers);
                            // }
                            if (isFullGrid && g_rerollMode) {
                                if (UI::IsMouseClicked(UI::MouseButton::Left)) {
                                    g_rerollMode = false;
                                    RerollingIdx = idx;
                                    startnew(CoroutineFunc(RerollMap));
                                }
                            } else {
                                if ((isFullGrid ? fullGridDC : smallGridDC).IsDoubleClicked(idx)) {
                                    startnew(CoroutineFunc(map.OnClickPlayMapCoro));
                                    if (isFullGrid && IsPublished()) g_fullGridShow = false;
                                }
                            }
                            if (UI::IsMouseClicked(UI::MouseButton::Right)) {
                                map.OpenFullView();
                            }
                            UI::EndTooltip();
                        }

                        if (isFullGrid) {
                            UI::PushFontSize(
                                Math::Min(
                                    20,
                                    Math::Max(10, GridSize.x / 30)
                                )
                            );
                            const auto textSz = UI::MeasureString("T");
                            drawList.PushClipRect(cellRect);
                            const auto namePos = cellPos + vec2(0, cellSz.y - textSz.y);
                            drawList.AddRectFilled(
                                vec4(namePos, vec2(cellSz.x + 10, textSz.y + 10)),
                                vec4(0,0,0,.9)
                            );
                            drawList.AddText(namePos + vec2(4, 0), vec4(1), map.Track_Name);
                            drawList.PopClipRect();
                            UI::PopFontSize();
                        }
                        if (isFullGrid || isHovering) {
                            if (g_mapPlayers.Exists(mapUid)) {
                                const string[]@ players = cast<string[]@>(g_mapPlayers[mapUid]);
                                if (players.Length > 0) {
                                    const string playersCount = tostring(players.Length);
                                    // UI::PushFontSize(UI::GetFontSize() - 1);
                                    UI::PushFontSize(
                                        Math::Min(
                                            20,
                                            Math::Max(10, GridSize.x / 30)
                                        )
                                    );
                                    const auto textSz = UI::MeasureString(playersCount);
                                    const auto countPos = cellPos + cellSz - textSz - vec2(2, 1);
                                    drawList.PushClipRect(cellRect);
                                    drawList.AddRectFilled(
                                        vec4(countPos - vec2(2, 1), vec2(cellSz.x + 10, textSz.y + 10)),
                                        vec4(0,0,0,1)
                                    );
                                    drawList.AddText(countPos, vec4(.1, 1., .1, 1), playersCount);
                                    drawList.PopClipRect();
                                    UI::PopFontSize();
                                }
                            }
                        }

                    }
                }
                gridRendered = true;
                UI::End();
            }

            const auto controlButtonSize = vec2(100 * UI::GetScale(), 0);

            if (!isFullGrid && gridRendered && CreatedTimestamp != -1 && (UI::IsOverlayShown() ? true : !S_hideSmallGridInfo)) {
                vec4 timerRect;
                {
                    UI::SetNextWindowSizeConstraints(100, 100, 2000, 2000);
                    UI::Begin("info", UI::WindowFlags::AlwaysAutoResize | UI::WindowFlags::NoScrollbar | UI::WindowFlags::NoMove | UI::WindowFlags::NoTitleBar);

                    UI::PushStyleColor(UI::Col::Text, vec4(.22, .933, .345, 1));
                    UI::PushFont(UI::Font::DefaultBold);
                    UI::PushFontSize(40);
                    const auto timeSinceStart = Time::Format((Time::Stamp - CreatedTimestamp) * 1000, false, true, true);
                    UI::SetCursorPos(vec2((UI::GetWindowSize().x - UI::MeasureString(timeSinceStart).x) / 2, UI::GetCursorPos().y));
                    UI::Text(timeSinceStart);
                    // UI::NewLine();
                    UI::PopFontSize();
                    UI::PopFont();
                    UI::PopStyleColor();
                    if (g_fullGridShow && UI::Button("Hide full grid", controlButtonSize)) {
                        g_fullGridShow = false;
                    } else if (!g_fullGridShow && UI::Button("Show full grid", controlButtonSize)) {
                        g_fullGridShow = true;
                    }
                    // UI::SameLine();
                    // if (g_showPlayersWindow && UI::Button("Hide players")) {
                    //    g_showPlayersWindow = false;
                    // } else if (!g_showPlayersWindow && UI::Button("Show players")) {
                    //    g_showPlayersWindow = true;
                    // }
                    UI::SameLine();
                    if (S_showChat && UI::Button("Hide chat", controlButtonSize)) {
                        S_showChat = false;
                    } else if (!S_showChat && UI::Button("Show chat" + (newMessages ? " \\$fe1" : ""), controlButtonSize)) {
                        S_showChat = true;
                    }
                    if (newMessages) {
                       AddSimpleTooltip("You have unread messages");
                    }

                    // UI::SetCursorPos(UI::GetCursorPos() + vec2(60 * UI::GetScale(), 0));
                    if (!g_rerollMode && UI::ButtonColored("Reroll map", 180./360., 1., 0.45, size: controlButtonSize)) {
                        if (AuthorUid == g_currentUserUid) {
                            g_rerollMode = true;
                            g_fullGridShow = true;
                        }
                    } else if (g_rerollMode && UI::ButtonColored("Cancel reroll", .0, 1, 0.5, size: controlButtonSize)) {
                        g_rerollMode = false;
                    }
                    if (AuthorUid != g_currentUserUid) {
                       AddSimpleTooltip("Only grid creator can reroll maps.");
                    }
                    UI::SameLine();
                    if (UI::ButtonColored("Leave grid", .0, 1, 0.5, size: controlButtonSize)) {
                        Leave();
                    }

                    auto sz = UI::GetWindowSize();
                    UI::SetWindowPos(GridPosition + vec2(GridSize.x / 2 - sz.x / 2, GridSize.y + 10));
                    timerRect = vec4(UI::GetWindowPos(), sz);
                    UI::End();
                }

            }

        }

        void DrawPlayers() {
            if (!g_showPlayersWindow) return;
            if (UI::Begin("Players in " + Name, g_showPlayersWindow, UI::WindowFlags::NoCollapse)) {
                UI::End();
            }
        }

        void DrawChat() {
            if (!IsPublished()) return;
            UI::SetNextWindowPos(int(S_chatWindow.x), int(S_chatWindow.y));
            UI::SetNextWindowSize(int(S_chatWindow.z), int(S_chatWindow.w));
            if (S_showChat) {
                UI::SetNextWindowSizeConstraints(100, 100, 2000, 2000);
                if (UI::Begin("Chat of " + Name, S_showChat, UI::WindowFlags::NoBackground | UI::WindowFlags::NoCollapse)) {
                    auto drawList = UI::GetWindowDrawList();
                    drawList.AddRectFilled(vec4(UI::GetWindowPos(), UI::GetWindowSize()), Colors::CHAT_BG);
                    UI::AlignTextToFramePadding();
                    UI::FieldName("Message: ", 0);
                    // UI::SetNextItemWidth(300);
                    bool enterPressed;
                    pendingMessage = UI::InputText("##message", pendingMessage, enterPressed, UI::InputTextFlags::EnterReturnsTrue).Trim();
                    UI::SetItemDefaultFocus();
                    bool validMessage = pendingMessage.Length <= 100 && pendingMessage.Length > 0;
                    UI::SameLine();
                    UI::BeginDisabled(!validMessage);
                    if ((UI::Button("send") || enterPressed)) {
                        if (validMessage) {
                            startnew(CoroutineFuncUserdataString(DoSendMessage), pendingMessage);
                            pendingMessage = "";
                        }
                    }
                    UI::EndDisabled();
                    if (!validMessage && pendingMessage.Length != 0) {
                        UI::Text("\\$f60" + Icons::ExclamationTriangle + " message is too long. Max 100 chars." );
                    }

                    if (UI::BeginChild("##messages")) {
                        UI::PushStyleVar(UI::StyleVar::ItemSpacing, vec2(0, 0));
                        for (int i = 0; i < Messages.Length; i++) {
                            const auto msg = Messages[i];
                            UI::AlignTextToFramePadding();
                            UI::TextWrapped(" \\$777" + Time::FormatString("%H:%M:%S", msg.Timestamp) + " \\$fff" + msg.AuthorDisplayName + ": \\$ddd" + msg.Message);
                            if (UI::IsItemHovered()) {
                                ShowSimpleTooltip(Icons::Kenney::MouseLeftButton + " LMB to copy message text " + Icons::Clipboard);
                                if (UI::IsMouseClicked(UI::MouseButton::Left)) {
                                    IO::SetClipboard(msg.Message);
                                    Notify("Message was copied into clipboard");
                                }
                            }
                        }
                        if (newMessages) {
                            UI::SetScrollHereY();
                            newMessages = false;
                        }
                        UI::PopStyleVar();
                    }
                    UI::EndChild();

                    S_chatWindow = vec4(UI::GetWindowPos(), UI::GetWindowSize()) / UI::GetScale();
                    UI::End();
                }
            }
        }

        string pendingMessage = "";
    }
}
