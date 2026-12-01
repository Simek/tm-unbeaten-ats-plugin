bool g_isUserTrusted = false;

[Setting hidden]
bool g_showWindow = false;

[Setting hidden]
int S_MainSelectedTab = 0;

TabGroup@ RootTabGroup = CreateRootTabGroup();

[Setting hidden]
vec2 g_mainWindowSize = vec2(1150, 600);

void UI_Main_Render() {
    if (!g_showWindow) return;
    if (g_UnbeatenATs is null && !updatingATs) {
        startnew(GetUnbeatenATsInfo);
    }

    if (UI::g_measureStack.Length > 0) {
       warn("g_measureStack was not cleared out!");
       UI::g_measureStack.RemoveRange(0, UI::g_measureStack.Length);
    }

    if (UI::g_fieldStack.Length > 0) {
       warn("g_fieldStack was not cleared out!");
       UI::g_fieldStack.RemoveRange(0, UI::g_fieldStack.Length);
    }

    UI::SetNextWindowSize(uint(g_mainWindowSize.x), uint(g_mainWindowSize.y), UI::Cond::Appearing);
    if (UI::Begin(MenuTitle, g_showWindow, UI::WindowFlags::NoCollapse)) {
        const auto sz = UI::GetWindowSize();
        g_mainWindowSize = sz / UI::GetScale();

        if (g_UnbeatenATs is null || !g_UnbeatenATs.LoadingDone) {
            UI::Text("Loading Unbeaten ATs...");
        } else {
            RootTabGroup.DrawTabs();
        }
    }
    UI::End();

    ReportMapDialog::Render();
    AddMissingMapDialog::Render();
    MapNotesDialog::Render();
}

TabGroup@ CreateRootTabGroup() {
    auto root = RootTabGroupCls();
    ListMapsTab(root);
    PlayRandomTab(root);
    RecentlyBeatenMapsTab(root);
    ListHiddenMapsTab(root);
    // UnbeatenATRoomsTab(root);
    GridModeTab(root);
    MapInfoTab(root);
    TogetherTab(root);
    LeaderboardTab(root);
    DailyLeaderboardTab(root);
    AboutTab(root);
    return root;
}


void DrawOldAPIWarning() {
    if (S_API_Choice == UnbeatenATsAPI::XertroVs_API) {
        UI::TextWrapped("\\$f60" + Icons::ExclamationTriangle + "You are using deprecated XertroVs API, which is currently not updating maps. You should probably switch to Teggots API in settings, which has up to date list of maps, but some features are not supported.");
    }
}

class ListMapsTab : Tab {
    ListMapsTab(TabGroup@ parent) {
        super(parent, "List Maps", "");
    }
    ListMapsTab(TabGroup@ parent, const string &in name, const string &in icon) {
        super(parent, name, icon);
    }

    void DrawInner() override {
        if (g_UnbeatenATs is null || !g_UnbeatenATs.LoadingDone) {
            UI::Text("Loading Unbeaten ATs...");
            return;
        }

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.25, .25, .25, .5));
        DrawTable();
        UI::PopStyleColor();
    }

    int tableFlags = UI::TableFlags::SizingStretchProp | UI::TableFlags::Resizable | UI::TableFlags::RowBg | UI::TableFlags::ScrollY;

    void DrawTable() {
        UI::AlignTextToFramePadding();
        DrawOldAPIWarning();

        DrawUnbeatenTracksCount();
        UI::SameLine();
        DrawRefreshButton();

        UI::SameLine();
        if (UI::Button(Icons::Kenney::Grid + " Generate grid")) {
            g_setSelectedTab = "Grid Mode";
        }

        if (g_isUserTrusted) {
            UI::SameLine();
            if (UI::Button("Add missing Map")) {
                AddMissingMapDialog::OpenNew();
            }
        }

        UI::SameLine();
        UI::Text("|");
        UI::SameLine();
        g_UnbeatenATs.DrawFilters();

        if (UI::BeginChild("unbeaten-ats-table")) {
            if (UI::BeginTable("unbeaten-ats", 11, tableFlags)) {
                UI::TableSetupColumn("", UI::TableColumnFlags::WidthFixed, 40);
                UI::TableSetupColumn("TMX ID", UI::TableColumnFlags::WidthFixed, 70 + 50);
                UI::TableSetupColumn("Map Name", UI::TableColumnFlags::WidthStretch);
                UI::TableSetupColumn("Mapper", UI::TableColumnFlags::WidthFixed, 120);
                UI::TableSetupColumn("Tags", UI::TableColumnFlags::WidthFixed, 100);
                UI::TableSetupColumn("AT", UI::TableColumnFlags::WidthFixed, 75);
                UI::TableSetupColumn("WR", UI::TableColumnFlags::WidthFixed, 75);
                UI::TableSetupColumn("Missing Time", UI::TableColumnFlags::WidthFixed, 75);
                UI::TableSetupColumn("# Players", UI::TableColumnFlags::WidthFixed, 46);
                UI::TableSetupColumn("Links (deprecated)", UI::TableColumnFlags::WidthFixed, 85);
                UI::TableSetupColumn("More", UI::TableColumnFlags::WidthFixed, 40);
                UI::TableSetupScrollFreeze(0, 1);
                UI::TableHeadersRow();

                UI::ListClipper clip(g_UnbeatenATs.filteredMaps.Length);
                while (clip.Step()) {
                    for (int i = clip.DisplayStart; i < clip.DisplayEnd; i++) {
                        g_UnbeatenATs.filteredMaps[i].DrawUnbeatenTableRow(i + 1);
                    }
                }

                UI::EndTable();
            }
        }
        UI::EndChild();
    }
}

class ListHiddenMapsTab : Tab {
    ListHiddenMapsTab(TabGroup@ parent) {
        super(parent, "Impossible Maps", "");
    }
    ListHiddenMapsTab(TabGroup@ parent, const string &in name, const string &in icon) {
        super(parent, name, icon);
    }

    void DrawInner() override {
        if (g_UnbeatenATs is null || !g_UnbeatenATs.LoadingDone) {
            UI::Text("Loading Unbeaten ATs...");
            return;
        }

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.25, .25, .25, .5));
        DrawTable();
        UI::PopStyleColor();
    }

    int tableFlags = UI::TableFlags::SizingStretchProp | UI::TableFlags::Resizable | UI::TableFlags::RowBg | UI::TableFlags::ScrollY;

    void DrawTable() {
        UI::AlignTextToFramePadding();
        DrawOldAPIWarning();
        UI::Text("# Impossible Unbeaten Tracks: " + g_UnbeatenATs.hiddenMaps.Length + " (Filtered: "+g_UnbeatenATs.filteredHiddenMaps.Length+")");
        UI::SameLine();
        DrawRefreshButton();

        UI::SameLine();
        UI::Text("|");
        UI::SameLine();
        g_UnbeatenATs.DrawFilters();

        if (UI::BeginChild("unbeaten-ats-table")) {
            if (UI::BeginTable("unbeaten-ats", 12, tableFlags)) {
                UI::TableSetupColumn("", UI::TableColumnFlags::WidthFixed, 40);
                UI::TableSetupColumn("TMX ID", UI::TableColumnFlags::WidthFixed, 70 + 50);
                UI::TableSetupColumn("Map Name", UI::TableColumnFlags::WidthStretch);
                UI::TableSetupColumn("Mapper", UI::TableColumnFlags::WidthFixed, 120);
                UI::TableSetupColumn("Tags", UI::TableColumnFlags::WidthFixed, 100);
                UI::TableSetupColumn("AT", UI::TableColumnFlags::WidthFixed, 75);
                UI::TableSetupColumn("WR", UI::TableColumnFlags::WidthFixed, 75);
                UI::TableSetupColumn("Missing Time", UI::TableColumnFlags::WidthFixed, 75);
                UI::TableSetupColumn("# Players", UI::TableColumnFlags::WidthFixed, 46);
                UI::TableSetupColumn("Links (deprecated)", UI::TableColumnFlags::WidthFixed, 85);
                UI::TableSetupColumn("Reason", UI::TableColumnFlags::WidthFixed, 50);
                UI::TableSetupColumn("More", UI::TableColumnFlags::WidthFixed, 40);
                UI::TableSetupScrollFreeze(0, 1);
                UI::TableHeadersRow();

                UI::ListClipper clip(g_UnbeatenATs.filteredHiddenMaps.Length);
                while (clip.Step()) {
                    for (int i = clip.DisplayStart; i < clip.DisplayEnd; i++) {
                        g_UnbeatenATs.filteredHiddenMaps[i].DrawHiddenUnbeatenTableRow(i + 1);
                    }
                }

                UI::EndTable();
            }
        }
        UI::EndChild();
    }
}


void DrawRefreshButton() {
    UI::BeginDisabled(S_API_Choice == UnbeatenATsAPI::XertroVs_API && g_UnbeatenATs.LoadingDoneTime + (5 * 60 * 1000) > int(Time::Now));
    if (UI::Button(Icons::Refresh + " Refresh")) {
        g_UnbeatenATs.StartRefreshData();
    }
    UI::EndDisabled();
}

bool HasDailyChallenge() {
    return g_DailyChallenge !is null && g_DailyChallenge.MapId > 0;
}

UnbeatenATMap@ FindDailyChallengeMap() {
    if (!HasDailyChallenge() || g_UnbeatenATs is null) return null;

    for (uint i = 0; i < g_UnbeatenATs.maps.Length; i++) {
        auto map = g_UnbeatenATs.maps[i];
        if (map !is null && map.TrackID == g_DailyChallenge.MapId) return map;
    }

    return null;
}

void DrawDailyChallengeActions(UnbeatenATMap@ map) {
    const bool hasChallenge = HasDailyChallenge();
    const bool isBeaten = map is null || map.IsBeaten;
    const bool canPlay = hasChallenge && !isBeaten;
    string label;
    if (!hasChallenge) {
        label = g_DailyChallenge !is null && g_DailyChallenge.Error.Length > 0 ? "Daily challenge unavailable" : "Daily challenge loading...";
    } else if (isBeaten) {
        label = "Daily challenge beaten";
    } else {
        label = Icons::Play + " Play daily challenge";
    }

    const string refreshLabel = Icons::Refresh + " Refresh";
    const float framePadding = UI::GetStyleVarVec2(UI::StyleVar::FramePadding).x;
    const float challengeControlWidth = UI::MeasureString(label).x + (canPlay ? framePadding * 2 : 0);
    const float refreshButtonWidth = UI::MeasureString(refreshLabel).x + framePadding * 2;
    const float actionSpacing = UI::GetStyleVarVec2(UI::StyleVar::ItemSpacing).x;
    UI::SameLine(UI::GetCursorPos().x + UI::GetContentRegionAvail().x - challengeControlWidth - refreshButtonWidth - actionSpacing);

    if (canPlay) {
        UI::PushStyleColor(UI::Col::Button, vec4(.2, .7, .1, .5));
        UI::PushStyleColor(UI::Col::ButtonActive, vec4(.2, .7, .1, .4));
        UI::PushStyleColor(UI::Col::ButtonHovered, vec4(.2, .7, .1, .8));
        if (UI::Button(label)) {
            startnew(CoroutineFunc(PlayDailyChallenge));
        }
        UI::PopStyleColor(3);

        string tooltip = map.Track_Name
            + "\nTMX: " + map.TrackID
            + "\nTags: " + map.TagNames
            + "\nAT: " + Time::Format(map.AuthorTime);
        AddSimpleTooltip(tooltip, 600);
    } else {
        UI::TextDisabled(label);
        if (!hasChallenge && g_DailyChallenge !is null && g_DailyChallenge.Error.Length > 0) {
            AddSimpleTooltip(g_DailyChallenge.Error, 600);
        }
    }

    UI::SameLine();
    if (UI::Button(refreshLabel)) g_DailyLeaderboard.StartRefreshData();
}

void PlayDailyChallenge() {
    int mapId = g_DailyChallenge.MapId;
    if (mapId <= 0) return;
    MarkTrackPlayed(mapId);
    LoadMapNow(MapMonitor::MapUrl(mapId));
}

void DrawLbRefreshButton() {
    UI::SameLine();
    UI::BeginDisabled(S_API_Choice == UnbeatenATsAPI::Teggots_API || g_UnbeatenATsLeaderboard.LoadingDoneTime + (5 * 60 * 1000) > int(Time::Now));
    if (UI::Button("Refresh")) {
        g_UnbeatenATsLeaderboard.StartRefreshData();
    }
    UI::EndDisabled();
}


enum RecentlyBeatenList {
    All,
    First_100k_Only,
    First_200k_Only,
    First_300k_Only,
    XXX_Last
}

class RecentlyBeatenMapsTab : ListMapsTab {

    RecentlyBeatenMapsTab(TabGroup@ parent) {
        super(parent, "Recently Beaten", "");
    }

    RecentlyBeatenList showList = RecentlyBeatenList::All;

    void DrawTable() override {
        UI::AlignTextToFramePadding();
        DrawOldAPIWarning();
        UI::Text("Recently Beaten ATs:");
        UI::SameLine();
        DrawRefreshButton();

        if (UI::BeginCombo("Track List", tostring(showList))) {
            for (int i = 0; i < int(RecentlyBeatenList::XXX_Last); i++) {
                if (UI::Selectable(tostring(RecentlyBeatenList(i)), i == int(showList))) {
                    showList = RecentlyBeatenList(i);
                }
            }
            UI::EndCombo();
        }

        if (UI::BeginChild("unbeaten-ats-table")) {
            if (UI::BeginTable("unbeaten-ats", 10, tableFlags)) {

                UI::TableSetupColumn("", UI::TableColumnFlags::WidthFixed, 50);
                UI::TableSetupColumn("TMX ID", UI::TableColumnFlags::WidthFixed, 70 + 50);
                UI::TableSetupColumn("Map Name", UI::TableColumnFlags::WidthStretch);
                UI::TableSetupColumn("Mapper", UI::TableColumnFlags::WidthFixed, 120);
                // UI::TableSetupColumn("Tags", UI::TableColumnFlags::WidthFixed, 100);
                UI::TableSetupColumn("AT", UI::TableColumnFlags::WidthFixed, 70);
                UI::TableSetupColumn("WR", UI::TableColumnFlags::WidthFixed, 70);
                UI::TableSetupColumn("Beaten By", UI::TableColumnFlags::WidthFixed, 120);
                // UI::TableSetupColumn("Beaten Ago", UI::TableColumnFlags::WidthFixed, 70);
                UI::TableSetupColumn("# Players", UI::TableColumnFlags::WidthFixed, 46);
                UI::TableSetupColumn("Links (deprecated)", UI::TableColumnFlags::WidthFixed, 100);
                UI::TableSetupColumn("More", UI::TableColumnFlags::WidthFixed, 40);

                UI::TableSetupScrollFreeze(0, 1);
                UI::TableHeadersRow();

                UnbeatenATMap@[]@ theList;
                switch (showList) {
                    case RecentlyBeatenList::All: {
                        @theList = g_UnbeatenATs.recentlyBeaten;
                        break;
                    }
                    case RecentlyBeatenList::First_100k_Only: {
                        @theList = g_UnbeatenATs.recentlyBeaten100k;
                        break;
                    }
                    case RecentlyBeatenList::First_200k_Only: {
                        @theList = g_UnbeatenATs.recentlyBeaten200k;
                        break;
                    }
                    case RecentlyBeatenList::First_300k_Only: {
                        @theList = g_UnbeatenATs.recentlyBeaten300k;
                        break;
                    }
                }

                UI::ListClipper clip(theList.Length);
                while (clip.Step()) {
                    for (int i = clip.DisplayStart; i < clip.DisplayEnd; i++) {
                        theList[i].DrawBeatenTableRow(i + 1);
                    }
                }

                UI::EndTable();
            }
        }
        UI::EndChild();
    }
}

void DrawUnbeatenTracksCount() {
    UI::Text("# Unbeaten Tracks: " + g_UnbeatenATs.legitMapsCount + " (Filtered: "+g_UnbeatenATs.filteredMaps.Length+")");
}

class PlayRandomTab : Tab {
    PlayRandomTab(TabGroup@ parent) {
        super(parent, "Play Random", "");
    }

    UnbeatenATMap@ chosen = null;

    void DrawInner() override {
        UI::AlignTextToFramePadding();
        DrawOldAPIWarning();
        DrawUnbeatenTracksCount();
        UI::SameLine();
        DrawRefreshButton();
        UI::SameLine();
        UI::Text("|");
        UI::SameLine();
        g_UnbeatenATs.DrawFilters();
        UI::Separator();
        if (chosen is null) {
            if (UI::Button("Pick a Random Map")) {
                PickRandom();
            }
        } else {
            UI::AlignTextToFramePadding();
            chosen.DrawMapInfoStart();
            UI::SameLine();
            if (UI::ButtonColored("Reroll", 0.3)) {
                startnew(CoroutineFunc(PickRandom));
            }
            chosen.DrawMapInfoEnd();
            if (chosen is null) return;
#if DEV
            UI::Text("Curr Rules Time: " + GetServerCurrentRulesElapsedMillis());
            UI::Text("Rules Start: " + GetRulesStartTime());
            UI::Text("Rules Now: " + PlaygroundNow());
            UI::Text("Rules End: " + GetRulesEndTime());
#endif
        }
    }

    void PickRandom() {
        if (g_UnbeatenATs.filteredMaps.Length == 0) {
            @chosen = null;
        } else {
            auto ix = Math::Rand(0, g_UnbeatenATs.filteredMaps.Length);
            @chosen = g_UnbeatenATs.filteredMaps[ix];
        }
    }
}

string g_selectedMapUid = "";

class MapInfoTab : Tab {
    MapInfoTab(TabGroup@ parent) {
        super(parent, "Map Info", "");
    }

    void DrawInner() override {
        UI::AlignTextToFramePadding();
        DrawOldAPIWarning();
        DrawRefreshButton();

        if (g_UnbeatenATs is null || !g_MapDB.Exists(g_selectedMapUid)) {
            UI::AlignTextToFramePadding();
            UI::Text("No map is selected");
            return;
        }

        auto map = cast<UnbeatenATMap@>(g_MapDB[g_selectedMapUid]);
        if (map is null) {
            UI::AlignTextToFramePadding();
            UI::Text("No map is selected");
            return;
        }

        map.DrawMapInfoStart();
        map.DrawMapInfoEnd();
    }
}


class LeaderboardTab : Tab {
    LeaderboardTab(TabGroup@ parent) {
        super(parent, "Leaderboard", "");
    }

    bool get_IsVisible() override property {
        return S_API_Choice == UnbeatenATsAPI::XertroVs_API;
    }

    void DrawInner() override {
        DrawOldAPIWarning();
        if (g_UnbeatenATsLeaderboard is null) {
            startnew(GetUnbeatenLeaderboard);
            UI::Text("Loading Unbeaten ATs Leaderboard...");
            return;
        }

        if (!g_UnbeatenATsLeaderboard.LoadingDone) {
            UI::Text("Loading Unbeaten ATs Leaderboard...");
            UI::Text(g_UnbeatenATsLeaderboard.LoadProgress);
            return;
        }

        UI::AlignTextToFramePadding();
        UI::Markdown("## Unbeaten ATs Leaderboard");
        UI::AlignTextToFramePadding();
        UI::Text("Number of Players: " + g_UnbeatenATsLeaderboard.nbPlayers);
        DrawLbRefreshButton();

        UI::Text("Your Rank: #" + g_UnbeatenATsLeaderboard.GetPlayerRankStr(NadeoServices::GetAccountID()));

        if (UI::CollapsingHeader("About the LB")) {
            UI::TextWrapped("Scores are only added when you are the \\$<\\$isole\\$> player to first get the AT of a map, when the backend checks it.");
            UI::TextWrapped("This is not perfect, obviously, as many maps were not checked at the right time to know who was the first player to get the AT.");
            UI::TextWrapped("Currently, you can be the first to get the AT of your own maps. If this is abused, XertroV will code up a prevention and re-process the entire LB to remove these cases.");
            UI::Text("");
        }

        UI::Markdown("## Top 100");

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.25, .25, .25, .5));
        if (UI::BeginChild("unbeaten-ats-lb-table")) {
            DrawTable();
        }
        UI::EndChild();
        UI::PopStyleColor();
    }

    int tableFlags = UI::TableFlags::SizingStretchProp | UI::TableFlags::Resizable | UI::TableFlags::RowBg | UI::TableFlags::ScrollY;

    void DrawTable() {
        if (UI::BeginTable("unbeaten-ats-lb", 4, tableFlags)) {
            UI::TableSetupColumn("Rank", UI::TableColumnFlags::WidthFixed, 40);
            UI::TableSetupColumn("Score (# 1st ATs)", UI::TableColumnFlags::WidthFixed, 80);
            UI::TableSetupColumn("Name", UI::TableColumnFlags::WidthStretch);
            UI::TableSetupColumn("Links", UI::TableColumnFlags::WidthFixed, 100);
            UI::TableSetupScrollFreeze(0, 1);
            UI::TableHeadersRow();

            for (uint i = 0; i < g_UnbeatenATsLeaderboard.top100.Length; i++) {
                g_UnbeatenATsLeaderboard.top100[i].DrawUnbeatenLBRow();
            }

            UI::EndTable();
        }
    }
}

class UnbeatenATRoomsTab : Tab {
    UnbeatenATRoomsTab(TabGroup@ parent) {
        super(parent, "Unbeaten AT Rooms", "");
    }

    void DrawInner() override {
        UI::AlignTextToFramePadding();
        UI::Text("Unbeaten AT Rooms:");
        UI::Separator();
        UI::AlignTextToFramePadding();
        UI::Text("Coming soon...");
    }
}

const uint MAX_GRID_SIZE = 10;

class GridModeTab : Tab {
    GridModeTab(TabGroup@ parent) {
        super(parent, "Grid Mode", "");
    }
    GridModeTab(TabGroup@ parent, const string &in name, const string &in icon) {
        super(parent, name, icon);
    }

    void DrawInner() override {
        if (g_UnbeatenATs is null || !g_UnbeatenATs.LoadingDone) {
            UI::Text("Loading Unbeaten ATs...");
            return;
        }

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.25, .25, .25, .5));
        DrawTable();
        UI::PopStyleColor();
    }

    int tableFlags = UI::TableFlags::SizingStretchProp | UI::TableFlags::Resizable | UI::TableFlags::RowBg | UI::TableFlags::ScrollY;

    Image::Ref@ image;

    uint GridSize = 8;

    bool IsLoading = false;

    string GridCode = "";

    void DoOpenGridByCode() {
        const auto grid = GridMode::FetchGrid(GridCode);
        if (grid !is null) {
            grid.Open();
            GridCode = "";
        } else {
            NotifyError("Grid not found");
        }
        IsLoading = false;
    }
    void DoOpenGrid(const string &in uid) {
        const auto grid = GridMode::FetchGrid(uid);
        if (grid !is null) {
            grid.Open();
        } else {
            NotifyError("Something when wrong when joining grid");
        }
        IsLoading = false;
    }

    int TabFlags = UI::TabItemFlags::NoCloseWithMiddleMouseButton | UI::TabItemFlags::NoReorder;

    void DrawTable() {
        UI::AlignTextToFramePadding();
        DrawOldAPIWarning();

        DrawUnbeatenTracksCount();
        UI::SameLine();
        DrawRefreshButton();
        UI::SameLine();
        UI::Text("|");
        UI::SameLine();
        g_UnbeatenATs.DrawFilters(overrideDefault: true);

        UI::Separator();

        UI::Text("Maps are selected based on currently applied filters in \"List Maps\" tab.");
        UI::Text("\\$f70" + Icons::ExclamationTriangle + " Its highly recommened to refresh map pool before generating grid. Last refresh happened " + Time::Format((Time::Now - g_UnbeatenATs.LoadingDoneTime), false, true, true) + " ago");
        if (UI::Button((GridMode::g_currentGrid !is null && !GridMode::g_currentGrid.IsPublished()) ? "Reroll grid" : "Generate grid")) {
           g_UnbeatenATs.GenerateGrid(GridSize, GridMode::g_currentGrid is null ? "Unbeaten ATs" : GridMode::g_currentGrid.Name);
        }
        AddSimpleTooltip("Maps are selected based on currently applied filters in \"List Maps\" tab.", 600);

        UI::SameLine();
        UI::FieldName("Grid Size: ", 0);
        UI::SetNextItemWidth(80);
        if (UI::BeginCombo("##GridSize", GridSize + "x" + GridSize)) {
            for (int i = 2; i <= MAX_GRID_SIZE; i++) {
                if (UI::Selectable(i + "x" + i, i == GridSize)) {
                    GridSize = i;
                }
            }
            UI::EndCombo();
        }

        if (GridMode::g_currentGrid !is null && !GridMode::g_currentGrid.IsPublished()) {
            UI::Separator();
            UI::AlignTextToFramePadding();
            UI::Text("You have a pending grid. Other people wont see it untill you publish it.");
            UI::BeginDisabled(GridMode::g_currentGrid.IsPublishing);
            UI::AlignTextToFramePadding();
            UI::FieldName("Grid name: ", 0);
            UI::SetNextItemWidth(300);
            GridMode::g_currentGrid.Name = UI::InputText("##newGridName", GridMode::g_currentGrid.Name);
            bool isValid = GridMode::g_currentGrid.Name.Length > 0 && GridMode::g_currentGrid.Name.Length < 100;
            if (isValid) {
                UI::PushStyleColor(UI::Col::Button, vec4(.2, .7, .1, .5));
                if (UI::Button("Publish grid")) {
                    GridMode::g_currentGrid.Publish();
                }
                UI::PopStyleColor();
            } else {
                UI::PushStyleColor(UI::Col::Button, vec4(.4, .2, .0, .5));
                UI::Button("Publish grid");
                UI::PopStyleColor();
                AddSimpleTooltip("Please enter grid name to publish it");
            }
            UI::EndDisabled();
            if (!isValid && GridMode::g_currentGrid.Name.Length != 0) {
                UI::SameLine();
                UI::Text("\\$f60" + Icons::ExclamationTriangle + " name is too long. Max 100 chars." );
            }
            UI::SameLine();
            if (GridMode::g_fullGridShow && UI::Button("Hide pending grid")) {
                GridMode::g_fullGridShow = false;
            } else if (!GridMode::g_fullGridShow && UI::Button("Show pending grid")) {
                GridMode::g_fullGridShow = true;
            }
            UI::SameLine();
            if (UI::Button("Discard pending grid")) {
                GridMode::g_currentGrid.Leave();
            }
        }
        UI::Separator();

        UI::AlignTextToFramePadding();
        UI::FieldName("Open grid by code: ", 0);
        UI::SetNextItemWidth(100);
        UI::BeginDisabled(IsLoading);
        GridCode = UI::InputText("##GridCode", GridCode).Trim();
        UI::SameLine();
        UI::BeginDisabled(GridCode == "");
        if (UI::ButtonColored("Load", 135./360., 1., .4)) {
            IsLoading = true;
            startnew(CoroutineFunc(DoOpenGridByCode));
        }
        UI::EndDisabled();
        UI::EndDisabled();
        UI::SameLine();
        UI::BeginDisabled(GridMode::g_GridsListIsLoading || Time::Now - GridMode::g_GridsListLastRefresh < 2000);
        if (UI::Button(Icons::Kenney::Reload + " Reload list")) {
            GridMode::LoadActiveGrids();
            GridMode::LoadMyGrids();
        }
        UI::EndDisabled();

        if (UI::BeginChild("public-grids")) {
            UI::BeginTabBar("grids-table");
            if (UI::BeginTabItem("Public grids", TabFlags)) {
                if (GridMode::g_GridsListIsLoading) {
                    UI::AlignTextToFramePadding();
                    UI::Text("reloading list");
                } else {
                    DrawGrids("public grids", GridMode::Grids);
                }
                UI::EndTabItem();
            }
            if (UI::BeginTabItem("My grids", TabFlags)) {
                if (GridMode::g_MyGridsListIsLoading) {
                    UI::AlignTextToFramePadding();
                    UI::Text("reloading list");
                } else {
                    DrawGrids("my grids", GridMode::MyGrids);
                }
                UI::EndTabItem();
            }
            UI::EndTabBar();
        }
        UI::EndChild();
    }

    void DrawGrids(const string &in label, GridMode::Grid@[]@ &in grids) {
        if (UI::BeginTable(label, 7, tableFlags)) {
            UI::TableSetupColumn("", UI::TableColumnFlags::WidthFixed, 60);
            UI::TableSetupColumn("Code", UI::TableColumnFlags::WidthFixed, 85);
            UI::TableSetupColumn("Name", UI::TableColumnFlags::WidthStretch);
            UI::TableSetupColumn("Author", UI::TableColumnFlags::WidthFixed, 300);
            UI::TableSetupColumn("Created Ago", UI::TableColumnFlags::WidthFixed, 90);
            UI::TableSetupColumn("Size", UI::TableColumnFlags::WidthFixed, 40);
            UI::TableSetupColumn("# Players", UI::TableColumnFlags::WidthFixed, 80);
            UI::TableSetupScrollFreeze(0, 1);
            UI::TableHeadersRow();

            UI::ListClipper clip(grids.Length);
            while (clip.Step()) {
                for (int i = clip.DisplayStart; i < clip.DisplayEnd; i++) {
                    UI::TableNextRow();
                    auto grid = grids[i];
                    UI::TableNextColumn();
                    const bool disabled = IsLoading;
                    UI::BeginDisabled(disabled);
                    if (grid.Id == GridMode::S_currentGridId) {
                        UI::PushStyleColor(UI::Col::Button, vec4(.8, .2, .2, .6));
                        UI::PushStyleColor(UI::Col::ButtonActive, vec4(.8, .2, .2, .4));
                        UI::PushStyleColor(UI::Col::ButtonHovered, vec4(.8, .2, .2, .8));
                        if (UI::Button("Leave ##" + i)) {
                            grid.Leave();
                        }
                        UI::PopStyleColor();
                        UI::PopStyleColor();
                        UI::PopStyleColor();
                    } else {
                        if (UI::Button("Join ##" + i)) {
                            IsLoading = true;
                            startnew(CoroutineFuncUserdataString(DoOpenGrid), grid.Id);
                        }
                    }
                    UI::EndDisabled();
                    UI::TableNextColumn();
                    if (UI::Button(grid.Id + "##" + i)) {
                        IO::SetClipboard(grid.Id);
                        Notify("Grid code was copied into clipboard");
                    }
                    AddSimpleTooltip("Copy grid code");
                    UI::TableNextColumn();
                    UI::Text(grid.Name);
                    UI::TableNextColumn();
                    UI::Text(grid.AuthorDisplayName);
                    UI::TableNextColumn();
                    UI::Text(Time::Format((Time::Stamp - grid.CreatedTimestamp) * 1000, false, true, true));
                    UI::TableNextColumn();
                    UI::Text(grid.Size + "x" + grid.Size);
                    UI::TableNextColumn();
                    UI::Text(Icons::User + (GridMode::g_playerCount.Exists(grid.Id) ? int(GridMode::g_playerCount[grid.Id]) : 0));
                }
            }

            UI::EndTable();
        }
    }
}


class DailyLeaderboardTab : Tab {
    DailyLeaderboardTab(TabGroup@ parent) {
        super(parent, "Daily Leaderboard", "");
    }

    bool get_IsVisible() override property {
        return S_API_Choice != UnbeatenATsAPI::XertroVs_API;
    }

    void DrawInner() override {
        if (g_DailyLeaderboard is null) {
            startnew(GetDailyLeaderboard);
            UI::Text("Loading daily challenge leaderboard...");
            return;
        }

        if (!g_DailyLeaderboard.LoadingDone) {
            UI::Text("Loading daily challenge leaderboard...");
            return;
        }

        if (g_DailyLeaderboard.Error.Length > 0) {
            UI::TextWrapped(g_DailyLeaderboard.Error);
            if (UI::Button("Retry")) g_DailyLeaderboard.StartRefreshData();
            return;
        }

        UI::AlignTextToFramePadding();
        UI::PushFontSize(UI::GetFontSize() * 1.15);
        UI::Text("Daily Challenge Leaderboard");
        UI::PopFontSize();
        DrawDailyChallengeActions(FindDailyChallengeMap());
        int rank = g_DailyLeaderboard.GetPlayerRank(NadeoServices::GetAccountID());
        UI::AlignTextToFramePadding();

        UI::Text("Number of Players: " + g_DailyLeaderboard.players.Length);
        UI::SameLine();
        UI::TextDisabled("•");
        UI::SameLine();
        UI::Text("Your Rank:");
        UI::SameLine();

        if (rank < 0) {
          UI::TextDisabled("N/A");
        } else {
          UI::Text("#" + rank);
        }

        UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.25, .25, .25, .5));
        if (UI::BeginChild("daily-challenge-leaderboard-table")) {
            if (UI::BeginTable("daily-challenge-leaderboard", 6, UI::TableFlags::SizingStretchProp | UI::TableFlags::Resizable | UI::TableFlags::RowBg | UI::TableFlags::ScrollY)) {
                UI::TableSetupColumn("Rank", UI::TableColumnFlags::WidthFixed, 50);
                UI::TableSetupColumn("Records", UI::TableColumnFlags::WidthFixed, 60);
                UI::TableSetupColumn("Player", UI::TableColumnFlags::WidthStretch);
                UI::TableSetupColumn("Country", UI::TableColumnFlags::WidthFixed, 140);
                UI::TableSetupColumn("Last Record", UI::TableColumnFlags::WidthFixed, 100);
                UI::TableSetupColumn("Profile", UI::TableColumnFlags::WidthFixed, 50);
                UI::TableSetupScrollFreeze(0, 1);
                UI::TableHeadersRow();

                for (uint i = 0; i < g_DailyLeaderboard.players.Length; i++) {
                    g_DailyLeaderboard.players[i].DrawRow(int(i) + 1);
                }

                UI::EndTable();
            }
        }
        UI::EndChild();
        UI::PopStyleColor();
    }
}

class AboutTab : Tab {
    AboutTab(TabGroup@ parent) {
        super(parent, "About", "");
    }

    void DrawInner() override {
        UI::Markdown("## Unbeaten ATs");
        UI::AlignTextToFramePadding();
        UI::TextWrapped("A plugin by XertroV in collaboration with Satamari. Currently maintained by teggot.");

        UI::AlignTextToFramePadding();
        UI::TextWrapped("We have a website now thanks to @Simek: ");
        UI::SameLine();
        if (UI::Button("unbeaten.at")) {
           OpenBrowserURL("https://unbeaten.at");
        }

        UI::AlignTextToFramePadding();
        UI::TextWrapped("For the 100k project, please use Satamari's spreadsheet as the authoritative list. This plugin should be consided a \\$f80beta\\$z. Please report issues on the openplanet discord.");
        if (UI::Button("Open Satamari's Unbeaten ATs Spreadsheet")) {
            OpenBrowserURL("https://docs.google.com/spreadsheets/d/1YNJDa9u6LM34Rrf5BzJGj9IHkxG1nLIJZNu4DntdHb8/edit#gid=988833527");
        }
        UI::Separator();
        UI::AlignTextToFramePadding();
        UI::TextWrapped("Caveats with this plugin:");
        if (S_API_Choice == UnbeatenATsAPI::XertroVs_API) {
            UI::AlignTextToFramePadding();
            UI::TextWrapped("Unbeaten maps are re-checked once every 2 hours or so.\nImpossible maps, cheated ATs, broken maps may be included in these lists (in future they'll be removed based on a TMX map pack + manual flagging).\nSome maps with old TMX records incorrectly report being beaten by the first person to beat it on the Nadeo LBs.\nA map won't show up in recently beaten if multiple people beat it at once.");
        } else if (S_API_Choice == UnbeatenATsAPI::Teggots_API) {
            UI::TextWrapped("Map monitor gets new maps from tmx every 20-60 minutes. 7-days old maps are rechecked every 1-ish hour. All maps are refreshed every 2-ish hours.\nIf map becomes hidden on tmx, it would be hidden (eventually) in plugin too, rechecks about once a day.");
            UI::TextWrapped("There is a small admin team that volounteers to check/review suspicious maps to mark as impossible/cheated/broken on best effort basis.\nWe try to be very concervative with \"impossible\" and \"cheated\" statuses, and never rely on just AT being set with map validator plugin; we always prefer to put a community note about our suspicions if we are not 99% sure. However, its always just our opinion whether or not map is actually impossible and we are open to unmark or if mapper decides to proof map is possible.\nMost older maps are reviewed already, but new maps appear too fast, so the newer the map, the more the chance for it to be impossible but not marked.\n\"Comminity notes\" is a feature available to admins only and we dont really need/accept feedback from general users. You can try telling one of admins (if you know who they are :))");
        }
        UI::Separator();
        UI::AlignTextToFramePadding();
        UI::Text("Time since refresh: " + Time::Format(Time::Now - g_UnbeatenATs.LoadingDoneTime, false));
        UI::SameLine();
        DrawRefreshButton();
        UI::Separator();
        if (UI::Button("Export CSVs")) {
            startnew(ExportCSVs);
        }
        UI::TextDisabled("Note: You might want to refresh, first");
        // todo: raw links
    }
}

void ExportCSVs() {
    string unbeaten = IO::FromStorageFolder(tostring(Time::Stamp) + "-UnbeatenATs.csv");
    string recentAll = IO::FromStorageFolder(tostring(Time::Stamp) + "-RecentATs-All.csv");
    string recent100k = IO::FromStorageFolder(tostring(Time::Stamp) + "-RecentATs-100k.csv");

    ExportMapList(unbeaten, g_UnbeatenATs.maps);
    ExportMapList(recentAll, g_UnbeatenATs.recentlyBeaten);
    ExportMapList(recent100k, g_UnbeatenATs.recentlyBeaten100k);

    OpenExplorerPath(IO::FromStorageFolder("/"));
}

void ExportMapList(const string &in path, UnbeatenATMap@[] maps) {
    string ret = maps[0].CSVHeader();
    for (uint i = 0; i < maps.Length; i++) {
        ret += maps[i].CSVRow();
    }
    IO::File f(path, IO::FileMode::Write);
    f.Write(ret);
    NotifySuccess("Exported "+maps.Length+" maps to: " + path);
}


class TogetherTab : Tab {
    TogetherTab(TabGroup@ parent) {
        super(parent, "Together", "");
    }

    void DrawInner() override {
        UI::AlignTextToFramePadding();
        UI::Text("Together Mode (Club Room)");
#if !DEPENDENCY_BETTERROOMMANAGER
        UI::PushFontSize(30.0);
        UI::AlignTextToFramePadding();
        UI::Text("\\$fa6  --  Install \"Better Room Manager\" plugin to use Together mode.  --");
        UI::PopFontSize();
#endif

        UI::SeparatorText("Instructions");
        UI::AlignTextToFramePadding();
        UI::TextWrapped("Whenever you join a room, orange button (like one below) will appear next to play map both in 'List Maps' and 'Play Random' tabs. \\$f80You must be an admin in that club.");
        UI::ButtonColored(Icons::Play + Icons::BuildingO + "##together-example", 43.0 / 360.0, .75, .5);
        UI::SameLine();
        UI::TextWrapped("(this is just an preview of how that button looks)");

        UI::SeparatorText("Status");
        UI::AlignTextToFramePadding();
        UI::TextWrapped("Here you can see room status info and reset things if you need.");

        if (Together::IsReadyForMapChange) {
            UI::Text("No room change in progress");
        }

        if (Together::HasMapChangerTimedOut) {
            UI::Text("Map changer has timed out.");
            if (UI::Button("Hard Reset Map Changer")) {
                Together::ForceResetMapChanger();
            }
        }

#if DEPENDENCY_BETTERROOMMANAGER
        UI::SeparatorText("Fix Room Helper");

        UI::BeginDisabled(!UI::IsKeyDown(UI::Key::LeftShift));
        auto @changer = Together::mapChanger;
        UI::AlignTextToFramePadding();
        if (changer !is null) {
            auto params = changer.changeRoomParams;
            if (params !is null) {
                UI::Text("To enable, hold left shift");
                if (UI::Button("Run Room Error Correction Tool")) {
                    startnew(OnFailedToLoadCorrectMapCoro, params);
                }
            } else {
                UI::Text("No map change params found.");
            }
        } else {
            UI::Text("No map changer found.");
        }

        if (RoomErrorCorrection::HasActiveMsg) {
            UI::Text("Last Error Correction Msg: ");
            RoomErrorCorrection::Render();
        }
        UI::EndDisabled();
#endif

        UI::SeparatorText("Debug Info");

        UI::Text("Rules Elapsed: " + GetServerCurrentRulesElapsedMillis());
        UI::Text("Rules Start: " + GetRulesStartTime());
        UI::Text("Rules Now: " + PlaygroundNow());
        UI::Text("Rules End: " + GetRulesEndTime());
    }
}

namespace ReportMapDialog {
    ModalWindow@ g_dialog = null;

    void Render() {
        if (g_dialog is null) return;

        g_dialog.Render();
        if (g_dialog.ShouldClose()) {
            @g_dialog = null;
        };
    }

    void OpenNew(UnbeatenATMap@ map) {
        @g_dialog = Modal(map);
    }

    class Modal : ModalWindow {
        UnbeatenATMap@ map;
        string note;

        bool isSubmitting = false;

        Modal(UnbeatenATMap@ map) {
            super("Report Map##" + map.TrackID);
            @this.map = map;
        }

        void Draw() override {
            UI::AlignTextToFramePadding();

            UI::Text("Please note that you won't see report in the map list until you refresh the data.");

            UI::Text("ID " + map.TrackID + ": \"" + map.Track_Name + "\"");
            UI::Separator();

            UI::BeginDisabled(isSubmitting);
            note = UI::InputText("Note", note);

            UI::BeginDisabled(note == "");
            if (UI::Button("Submit Note")) {
                startnew(CoroutineFunc(Submit));
            }
            UI::EndDisabled();

            UI::SameLine();
            if (UI::Button("Close")) {
                Close();
            }

            if (isSubmitting) {
                UI::Text("Submitting...");
            }

            UI::EndDisabled();
        }

        void Submit() {
            isSubmitting = true;
            bool success = MapMonitor::ReportMap(map.TrackID, note);
            if (success) NotifySuccess("Successfuly added note to map " + map.TrackID);
            else NotifyError("Failed to add note to map " + map.TrackID);
            Close();
            isSubmitting = false;
        }
    }
}

namespace AddMissingMapDialog {
    ModalWindow@ g_dialog = null;

    void Render() {
        if (g_dialog is null) return;

        g_dialog.Render();
        if (g_dialog.ShouldClose()) {
            @g_dialog = null;
        };
    }

    void OpenNew() {
        @g_dialog = Modal();
    }

    class Modal : ModalWindow {
        int mapId;

        string errorMsg = "";

        bool isSubmitting = false;

        Modal() {
            super("Add missing map##");
        }

        void Draw() override {
            UI::AlignTextToFramePadding();

            UI::Text("Please note that you won't see new map in the list until you refresh the data.");

            UI::Separator();

            UI::BeginDisabled(isSubmitting);
            mapId = UI::InputInt("Map ID", mapId, 0);

            if (UI::Button("Submit")) {
                startnew(CoroutineFunc(SubmitMap));
            }
            UI::SameLine();
            if (UI::Button("Close")) {
                Close();
            }

            if (isSubmitting) {
                UI::Text("Submitting...");
            }

            UI::EndDisabled();
        }

        void SubmitMap() {
            isSubmitting = true;
            MapMonitor::AddMissingMap(mapId);
            Close();
            isSubmitting = false;
        }
    }
}

namespace MapNotesDialog {
    ModalWindow@ g_dialog = null;

    void Render() {
        if (g_dialog is null) return;

        g_dialog.Render();
        if (g_dialog.ShouldClose()) {
            @g_dialog = null;
        };
    }

    void OpenNew(const ReportedData@[] data) {
        @g_dialog = Modal(data);
    }

    class Modal : ModalWindow {
        ReportedData@[]@ data;

        string msg = "";

        Modal(ReportedData@[] &in data) {
            super("Map notes##");
            initialSize = vec2(800, 600);
            @this.data = data;
        }

        void Draw() override {
            UI::AlignTextToFramePadding();
            UI::Text("Community notes for this map:");
            for (uint j = 0; j < data.Length; j++) {
                const ReportedData@ rep = data[j];
                UI::Text(GetDisplayNameForWsid(rep.ReportedBy) + ": ");
                UI::SetNextItemWidth(700);
                UI::InputText("##Notes" + rep.ReportedBy, rep.Reason.Length > 0 ? rep.Reason : "<no reason>", UI::InputTextFlags::ReadOnly);
            }
        }

        bool Closeable() override  {
            return true;
        }
    }
}
