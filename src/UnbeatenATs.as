bool updatingATs = false;

string g_currentMapUid = "";

void UpdateCurrentMapUid() {
    while (true) {
        sleep(1000);
        try {
            auto app = GetApp();
            if (app is null) continue;
            if (app.Editor is null) {
                auto map = app.RootMap;
                if (map !is null) {
                    g_currentMapUid = map.MapInfo.MapUid;
                    continue;
                }
            }
            g_currentMapUid = "";
        } catch {
            warn("UpdateCurrentMapUid err: " + getExceptionInfo());
        }
    }
}

namespace Json {
    bool IsNull(Json::Value@ &in j) {
        return j is null || j.GetType() == Json::Type::Null;
    }
}

// main coro to get and set info
void GetUnbeatenATsInfo() {
    if (updatingATs) return;
    updatingATs = true;

    await(startnew(_GetUnbeatenATsInfo));

    updatingATs = false;
}

class MapRecord {
    string MapUid;
    int Score;
    MapRecord(const string &in mapUid, const int score) {
        MapUid = mapUid;
        Score = score;
    }

    void NotifyMapMonitor() {
        startnew(CoroutineFunc(RunNotifyMapMonitor));
    }
    void RunNotifyMapMonitor() {
        if (S_API_Choice != UnbeatenATsAPI::Teggots_API) return;

        if (g_UnbeatenATs !is null) {
            // Already beaten
            if (!g_MapDB.Exists(MapUid)) return;
            auto map = cast<UnbeatenATMap@>(g_MapDB[MapUid]);
            if (map is null || map.AuthorTime == -1 || Score > map.AuthorTime) return;
        } else {
            auto app = GetApp();
            if (app is null || app.Editor !is null) return;

            auto map = app.RootMap;
            if (map is null) return;
            auto pg = cast<CSmArenaClient>(app.CurrentPlayground);
            if (pg !is null && pg.Arena.Players.Length == 0) return;

            if (map.MapInfo.MapUid == MapUid) return;
            if (!map.MapType.Contains("Race")) return;

            // Not beaten
            if (map.TMObjective_AuthorTime < Score) return;
        }

        GridMode::MapBeaten(MapUid);
        MapMonitor::NotifyMapBeaten(MapUid);
    }
}

MapRecord@[] g_mapRecordQueue = {};

UnbeatenATsData@ g_UnbeatenATs = null;

void _GetUnbeatenATsInfo() {
    @g_UnbeatenATs = UnbeatenATsData();
    while (!g_UnbeatenATs.LoadingDone) yield();
}

dictionary g_MapDB = {};

UnbeatenATMap@ GetOrCreateMap(RawRow@ &in rawRow, const bool isBeaten = false) {
    const auto mapUid = rawRow.GetData("TrackUID");
    UnbeatenATMap@ map = null;
    if (g_MapDB.Exists(mapUid)) {
        @map = cast<UnbeatenATMap@>(g_MapDB[mapUid]);
    }
    if (map !is null) {
        if (isBeaten) map.IsBeaten = true;
        map.PopulateDynamicData(rawRow);
    } else {
        @map = UnbeatenATMap(rawRow, isBeaten);
        g_MapDB[map.TrackUID] = @map;
    }
    return map;
}

class UnbeatenATsData {
    Json::Value@ mainData;
    Json::Value@ recentData;
    dictionary keys;
    dictionary keysRB;
    private bool doneLoading = false;
    private bool doneLoadingRecent = false;
    int LoadingDoneTime = -1;

    UnbeatenATMap@[] maps;
    dictionary mapsByTrackID;
    int legitMapsCount = 0;
    UnbeatenATMap@[] hiddenMaps;
    UnbeatenATMap@[] filteredMaps;
    UnbeatenATMap@[] filteredHiddenMaps;

    UnbeatenATMap@[] recentlyBeaten;
    UnbeatenATMap@[] recentlyBeaten100k;
    UnbeatenATMap@[] recentlyBeaten200k;
    UnbeatenATMap@[] recentlyBeaten300k;

    UnbeatenATsData() {
        StartRefreshData();
    }

    void StartRefreshData() {
        doneLoading = false;
        doneLoadingRecent = false;
        maps = {};
        mapsByTrackID = {};
        legitMapsCount = 0;
        keys = {};
        keysRB = {};
        hiddenMaps = {};
        filteredMaps = {};
        filteredHiddenMaps = {};
        recentlyBeaten = {};
        recentlyBeaten100k = {};
        recentlyBeaten200k = {};
        recentlyBeaten300k = {};
        startnew(CoroutineFunc(this.RunInit));
        startnew(CoroutineFunc(this.RunRecentInit));
    }

    protected void RunInit() {
        RunGetQuery();
        yield();
        auto now = Time::Now;
        trace("Before LoadMapsFromJson: " + Time::Now);
        LoadMapsFromJson();
        trace("After LoadMapsFromJson: " + Time::Now);
        trace("it took " + (float(Time::Now - now) / 1000) + "s");
        yield();
        UpdateFiltered();
        doneLoading = true;
        if (LoadingDone)
            LoadingDoneTime = Time::Now;
    }

    protected void RunRecentInit() {
        RunGetRecent();
        yield();
        LoadRecentFromJson();
        yield();
        doneLoadingRecent = true;
        if (LoadingDone)
            LoadingDoneTime = Time::Now;
    }

    protected void RunGetQuery() {
        @mainData = MapMonitor::GetUnbeatenATsInfo();
    }

    protected void RunGetRecent() {
        @recentData = MapMonitor::GetRecentlyBeatenATsInfo();
    }

    protected void LoadMapsFromJson() {
        auto tracks = mainData['tracks'];
        auto keysJ = mainData['keys'];
        for (uint i = 0; i < keysJ.Length; i++) {
            keys[keysJ[i]] = i;
            if ((i+1) % 100 == 0) yield();
        }
        for (uint i = 0; i < tracks.Length; i++) {
            auto map = GetOrCreateMap(RawRow(tracks[i], keys));

            if (map.IsHidden) hiddenMaps.InsertLast(@map);
            else {
                maps.InsertLast(@map);
                const string trackID = tostring(map.TrackID);
                if (!mapsByTrackID.Exists(trackID)) mapsByTrackID[trackID] = @map;
                if (map.Hints.Length == 0) legitMapsCount++;
            }
            if ((i+1) % 100 == 0) yield();
        }
    }

    protected void LoadRecentFromJson() {
        auto keysJ = recentData['keys'];
        for (uint i = 0; i < keysJ.Length; i++) {
            keysRB[keysJ[i]] = i;
            if ((i+1) % 100 == 0) yield();
        }

        auto tracks = recentData['all']['tracks'];
        for (uint i = 0; i < tracks.Length; i++) {
            auto map = GetOrCreateMap(RawRow(tracks[i], keysRB), isBeaten: true);
            recentlyBeaten.InsertLast(@map);
            if ((i+1) % 100 == 0) yield();
        }

        if (recentData.HasKey('below100k'))
            IngestRecentMaps(recentData['below100k']['tracks'], recentlyBeaten100k, keysRB);
        if (recentData.HasKey('below200k'))
            IngestRecentMaps(recentData['below200k']['tracks'], recentlyBeaten200k, keysRB);
        if (recentData.HasKey('below300k'))
            IngestRecentMaps(recentData['below300k']['tracks'], recentlyBeaten300k, keysRB);
    }

    void IngestRecentMaps(Json::Value@ mapList, UnbeatenATMap@[]@ target, dictionary@ keysRB) {
        for (uint i = 0; i < mapList.Length; i++) {
            auto map = GetOrCreateMap(RawRow(mapList[i], keysRB), isBeaten: true);
            target.InsertLast(map);
            if ((i+1) % 100 == 0) yield();
        }
    }

    bool get_LoadingDone() {
        return doneLoading && doneLoadingRecent;
    }

    UnbeatenATMap@ GetMapByTrackID(int trackID) {
        if (trackID <= 0 || !LoadingDone) return null;
        const string key = tostring(trackID);
        if (!mapsByTrackID.Exists(key)) return null;
        return cast<UnbeatenATMap@>(mapsByTrackID[key]);
    }

    bool hiddenFilters = false;
    bool hiddenFiltersChanged = false;

    UnbeatenATFilters@ filters = UnbeatenATFilters();
    UnbeatenATSorting@ sorting = UnbeatenATSorting();
    void DrawFilters(bool overrideDefault = false) {
        const auto hidden = hiddenFiltersChanged ? hiddenFilters : overrideDefault;
        if (hidden) {
            if (UI::Button("Show Filters")) {
                hiddenFilters = false;
                hiddenFiltersChanged = true;
            }
            return;
        } else {
            if (UI::Button("Hide Filters")) {
                hiddenFilters = true;
                hiddenFiltersChanged = true;
            }
        }
        UI::SameLine();
        if (UI::ButtonColored("Reset filters", 0.0)) {
            filters.Reset();
            filters.MarkChanged();
        }

        filters.Draw();
        if (filters._changed) {
            startnew(CoroutineFunc(UpdateFiltered));
            filters._changed = false;
        }
        auto origSorting = UnbeatenATSorting(sorting);
        sorting.Draw();
        if (origSorting != sorting) {
            startnew(CoroutineFunc(UpdateSortOrder));
        }
    }

    int _updateCoroIdx = 0;

    void UpdateFiltered() {
        _updateCoroIdx++;  // used to detect if newer UpdateFiltered() already started
        auto idxx = _updateCoroIdx;
        filteredMaps.RemoveRange(0, filteredMaps.Length);
        filteredHiddenMaps.RemoveRange(0, filteredHiddenMaps.Length);
        filters.OnBeforeUpdate();
        uint lastPause = Time::Now;
        for (uint i = 0; i < maps.Length; i++) {
            if (lastPause + 4 < Time::Now) {
                yield();
                if (idxx != _updateCoroIdx) return;
                lastPause = Time::Now;
            }
            auto item = maps[i];
            if (filters.Matches(item)) {
                filteredMaps.InsertLast(item);
            }
        }
        for (uint i = 0; i < hiddenMaps.Length; i++) {
            if (lastPause + 4 < Time::Now) {
                yield();
                if (idxx != _updateCoroIdx) return;
                lastPause = Time::Now;
            }
            auto item = hiddenMaps[i];
            if (filters.Matches(item, isHidden: true)) {
                filteredHiddenMaps.InsertLast(item);
            }
        }
        UpdateSortOrder();
    }

    void UpdateSortOrder() {
        // too slow!
        // sorting.sort(filteredMaps);
    }

    void GenerateGrid(uint sz, const string &in name = "") {
        string[]@ maps = {};
        dictionary rolled = {};
        while (maps.Length < Math::Min(sz * sz, filteredMaps.Length)) {
            auto ix = Math::Rand(0, filteredMaps.Length);
            auto map = filteredMaps[ix];
            if (rolled.Exists(map.TrackUID)) continue;
            maps.InsertLast(map.TrackUID);
            rolled[map.TrackUID] = true;
        }
        auto grid = GridMode::Grid(maps, sz);
        if (name != "") {
           grid.Name = name;
        }
        grid.Open();
    }
}

enum Ord {
    EQ, LT, GT, LTE, GTE
}

enum IdRange {
    None = 0,
    R000_100K = 1,
    R100_200K = 2,
    R200_300K = 4,
    R300_400K = 8,
}

enum NotesFilter {
    None, OnlyWithNotes, OnlyWithoutNotes
}

funcdef void MarkChangedCB();

class UploadedDateFilter {
    int64 value = -1;
    string valueStr = "";
    bool success = true;

    void Validate(MarkChangedCB@ cb = null) {
        if (valueStr == "") {
            value = -1;
            success = true;
            if (cb !is null) cb();
        } else {
            try {
                auto newValue = Time::ParseFormatString("%Y-%m-%d", valueStr);
                if (newValue != value) {
                    value = newValue;
                    if (cb !is null) cb();
                }
                success = true;
            } catch {
                success = false;
            }
        }
    }

    void TryRestore(const string &in saved) {
        try {
            auto uploadedFrom = Json::Parse(saved);
            valueStr = string(uploadedFrom['valueStr']);
            Validate();
        } catch {}
    }

    string Save() {
        Json::Value saved = Json::Object();
        saved["valueStr"] = valueStr;
        return Json::Write(saved);
    }
}

namespace UI {
    class MultiSelectOption {
        string Label;
        int Value;

        MultiSelectOption(const string &in name, int value) {
            Label = name;
            Value = value;
        }
    }

    string g_multiSelectSearch = "";

    void DrawMultiselect(const string &in comboId, int[]@ selected, MultiSelectOption@[]@ allOptions, string[] labelLookup, const string &in noSelectedLabel, uint maxAllowed = 0, MarkChangedCB@ cb = null, bool enableSearch = true) {
        string label;
        if (selected.Length == 0) {
            label = noSelectedLabel;
        } else if (selected.Length <= 3) {
            label = labelLookup[selected[0]];
            for (uint i = 1; i < selected.Length; i++) {
                label += ", " + labelLookup[selected[i]];
            }
        } else {
            label = selected.Length + " selected";
        }
        auto tooMany = maxAllowed != 0 && selected.Length > maxAllowed;
        if (tooMany) {
            UI::PushStyleColor(UI::Col::Text, vec4(0.8, 0.8, 0.3, 1.0));
        }
        if (UI::BeginCombo(comboId, label)) {
            if (enableSearch) {
                if (UI::IsWindowAppearing()) g_multiSelectSearch = "";

                // UI::SetNextItemWidth(200);
                g_multiSelectSearch = UI::InputText("##"+comboId+"-search", g_multiSelectSearch);

                UI::Separator();
            }

            for (uint i = 0; i < allOptions.Length; i++) {
                const auto option = allOptions[i];
                if (option.Label == "") continue;
                if (!option.Label.ToLower().Contains(g_multiSelectSearch.ToLower())) {
                    continue;
                }

                int idx = selected.Find(option.Value);
                if (TrackedCheckbox(option.Label, idx != -1, cb)) {
                    if (idx == -1) {
                        selected.InsertLast(option.Value);
                        if (cb !is null) cb();
                    }
                } else {
                    if (idx != -1) {
                        selected.RemoveAt(idx);
                        if (cb !is null) cb();
                    }
                }
            }
            UI::EndCombo();
        }
        if (tooMany) {
            UI::PopStyleColor();
            AddSimpleTooltip("Any map can have " + maxAllowed + " tags at maximum. You should probably remove some tags or switch to OR mode.");
        }
        UI::SameLine();
        if (UI::ResetButton("×##" + comboId, selected.Length, 0)) {
            selected.RemoveRange(0, selected.Length);
            if (cb !is null) cb();
        }
    }

    const bool TrackedCheckbox(const string &in name, bool &in value, MarkChangedCB@ cb) {
        auto ret = UI::Checkbox(name, value);
        if (ret != value) cb();
        return ret;
    }

    void PushResetButtonColors(bool disabled) {
        if (disabled) {
            UI::PushStyleColor(UI::Col::Button, vec4(.2,.2,.2,.6));
            UI::PushStyleColor(UI::Col::ButtonActive, vec4(.2,.2,.2,.4));
            UI::PushStyleColor(UI::Col::ButtonHovered, vec4(.2,.2,.2,.9));
        } else {
            UI::PushStyleColor(UI::Col::Button, vec4(.9,.1,.1,.6));
            UI::PushStyleColor(UI::Col::ButtonActive, vec4(.9,.1,.1,.4));
            UI::PushStyleColor(UI::Col::ButtonHovered, vec4(.9,.1,.1,.9));
        }
    }
    void PopResetButtonColors() {
        UI::PopStyleColor();
        UI::PopStyleColor();
        UI::PopStyleColor();
    }

    bool ResetButton(const string &in label, int currentValue, const int defaultValue) {
        PushResetButtonColors(currentValue == defaultValue);
        UI::BeginDisabled(currentValue == defaultValue);
        auto clicked = UI::Button(label);
        UI::EndDisabled();
        PopResetButtonColors();
        return clicked;
    }

    bool ResetButton(const string &in label, string &in currentValue, const string &in defaultValue) {
        PushResetButtonColors(currentValue == defaultValue);
        UI::BeginDisabled(currentValue == defaultValue);
        auto clicked = UI::Button(label);
        UI::EndDisabled();
        PopResetButtonColors();
        return clicked;
    }
}

namespace FilterSettings {
    [Setting hidden]
    IdRange FilterIdRange;

    [Setting hidden]
    bool ReverseOrder;

    [Setting hidden]
    bool FilterNbPlayers;

    [Setting hidden]
    bool ShouldPassAtCheck;

    [Setting hidden]
    int NbPlayers;

    [Setting hidden]
    uint NbPlayersOrd;

    [Setting hidden]
    int LengthFilterMinMs;

    [Setting hidden]
    int LengthFilterMaxMs;

    [Setting hidden]
    string UploadedFromRaw;

    [Setting hidden]
    string UploadedBeforeRaw;

    [Setting hidden]
    NotesFilter NotesFilter;

    [Setting hidden]
    string IdFilter;

    [Setting hidden]
    string AuthorFilter;

    [Setting hidden]
    string MapNameFilter;

    [Setting hidden]
    string ExcludeMapNameFilter;

    [Setting hidden]
    string TagsFilterRaw;

    [Setting hidden]
    bool TagsFilterStrict;

    [Setting hidden]
    string ExcludeTagsFilterRaw;

    [Setting hidden]
    bool ShowOnlyNotes;

    [Setting hidden]
    bool ShowOnlyWithHints;

    [Setting hidden]
    string HintsFilterRaw;
}

class UnbeatenATFilters {
    UploadedDateFilter@ UploadedFrom;
    UploadedDateFilter@ UploadedBefore;

    // string BeatenByFilter = "";

    int[] HintsFilter;

    int[] TagsFilter;
    int[] ExcludeTagsFilter;

    UI::MultiSelectOption@[] tagsMultiselectOptions = {};

    bool _changed = false;
    void MarkChanged() {
        _changed = true;
    }

    UnbeatenATFilters() {
        @UploadedFrom = UploadedDateFilter();
        UploadedFrom.TryRestore(FilterSettings::UploadedFromRaw);
        @UploadedBefore = UploadedDateFilter();
        UploadedBefore.TryRestore(FilterSettings::UploadedBeforeRaw);

        TagsFilter = {};
        RestoreIntArray(FilterSettings::TagsFilterRaw, TagsFilter);
        ExcludeTagsFilter = {};
        RestoreIntArray(FilterSettings::ExcludeTagsFilterRaw, ExcludeTagsFilter);
        HintsFilter = {};
        RestoreIntArray(FilterSettings::HintsFilterRaw, HintsFilter);
    }

    void RestoreIntArray(string &in saved, int[]@ &in arr) {
        try {
            auto arrJ = Json::Parse(saved);
            arr.RemoveRange(0, arr.Length);
            for (uint i = 0; i < arrJ.Length; i++) {
                arr.InsertLast(arrJ[i]);
            }
        } catch {}
    }

    string ArrayToJson(int[]@ arr) {
        Json::Value arrJ = Json::Array();
        for (uint i = 0; i < arr.Length; i++) {
            arrJ.Add(arr[i]);
        }
        return Json::Write(arrJ);
    }

    void UploadedFromChanged() {
        MarkChanged();
        FilterSettings::UploadedFromRaw = UploadedFrom.Save();
    }

    void UploadedBeforeChanged() {
        MarkChanged();
        FilterSettings::UploadedBeforeRaw = UploadedBefore.Save();
    }

    void TagsFilterChanged() {
        MarkChanged();
        FilterSettings::TagsFilterRaw = Json::Write(TagsFilter);
    }

    void ExcludeTagsFilterChanged() {
        MarkChanged();
        FilterSettings::ExcludeTagsFilterRaw = Json::Write(ExcludeTagsFilter);
    }

    void HintsFilterChanged() {
        MarkChanged();
        FilterSettings::HintsFilterRaw = Json::Write(HintsFilter);
    }

    void Reset() {
        FilterSettings::FilterIdRange = IdRange::None;
        FilterSettings::ReverseOrder = false;
        FilterSettings::FilterNbPlayers = false;
        FilterSettings::ShouldPassAtCheck = false;
        FilterSettings::NbPlayers = 0;
        FilterSettings::NbPlayersOrd = Ord::LTE;
        FilterSettings::LengthFilterMinMs = 0;
        FilterSettings::LengthFilterMaxMs = -1;
        @UploadedFrom = UploadedDateFilter();
        FilterSettings::UploadedFromRaw = UploadedFrom.Save();
        @UploadedBefore = UploadedDateFilter();
        FilterSettings::UploadedBeforeRaw = UploadedBefore.Save();
        FilterSettings::NotesFilter = NotesFilter::None;
        FilterSettings::IdFilter = "";
        FilterSettings::AuthorFilter = "";
        FilterSettings::MapNameFilter = "";
        FilterSettings::ExcludeMapNameFilter = "";
        // BeatenByFilter = "";
        TagsFilter = {};
        FilterSettings::TagsFilterRaw = ArrayToJson(TagsFilter);
        FilterSettings::TagsFilterStrict = false;
        ExcludeTagsFilter = {};
        FilterSettings::ExcludeTagsFilterRaw = ArrayToJson(ExcludeTagsFilter);
        FilterSettings::ShowOnlyNotes = false;
        FilterSettings::ShowOnlyWithHints = false;
        HintsFilter = {};
        FilterSettings::HintsFilterRaw = "";
    }

    bool Matches(const UnbeatenATMap@ map, bool isHidden = false) {
        if (FilterSettings::FilterIdRange != IdRange::None) {
            bool isInRange = false;
            if (FilterSettings::FilterIdRange & IdRange::R000_100K > 0 &&      0 < map.TrackID && map.TrackID <= 100000) isInRange = true;
            if (FilterSettings::FilterIdRange & IdRange::R100_200K > 0 && 100000 < map.TrackID && map.TrackID <= 200000) isInRange = true;
            if (FilterSettings::FilterIdRange & IdRange::R200_300K > 0 && 200000 < map.TrackID && map.TrackID <= 300000) isInRange = true;
            if (FilterSettings::FilterIdRange & IdRange::R300_400K > 0 && 300000 < map.TrackID && map.TrackID <= 400000) isInRange = true;
            if (!isInRange) return false;
        }
        if (FilterSettings::ShowOnlyNotes && map.Reported.Length == 0) return false;
        if (FilterSettings::IdFilter.Length > 0 && !tostring(map.TrackID).StartsWith(FilterSettings::IdFilter)) return false;
        if (UploadedFrom.value > 0 && map.UploadedTimestamp < UploadedFrom.value) return false;
        if (UploadedBefore.value > 0 && map.UploadedTimestamp > UploadedBefore.value) return false;
        switch (FilterSettings::NotesFilter) {
            case NotesFilter::None: break;
            case NotesFilter::OnlyWithNotes:
                if (map.Reported.Length == 0) return false;
                break;
            case NotesFilter::OnlyWithoutNotes:
                if (map.Reported.Length > 0) return false;
                break;
        }
        if (FilterSettings::LengthFilterMinMs > 0 && map.AuthorTime < FilterSettings::LengthFilterMinMs) return false;
        if (FilterSettings::LengthFilterMaxMs > 0 && map.AuthorTime > FilterSettings::LengthFilterMaxMs) return false;
        if (FilterSettings::ShouldPassAtCheck && map.AtSetByPlugin) {
            if (map.Validation is null || !map.Validation.ValidationUploaded) return false;
        }
        if (FilterSettings::FilterNbPlayers) {
            if (FilterSettings::NbPlayersOrd == Ord::EQ && FilterSettings::NbPlayers != map.NbPlayers) return false;
            if (FilterSettings::NbPlayersOrd == Ord::LT && FilterSettings::NbPlayers >= map.NbPlayers) return false;
            if (FilterSettings::NbPlayersOrd == Ord::GT && FilterSettings::NbPlayers <= map.NbPlayers) return false;
            if (FilterSettings::NbPlayersOrd == Ord::LTE && FilterSettings::NbPlayers > map.NbPlayers) return false;
            if (FilterSettings::NbPlayersOrd == Ord::GTE && FilterSettings::NbPlayers < map.NbPlayers) return false;
        }
        if (!MatchString(authorSParts, map.AuthorDisplayName)) return false;
        if (!MatchString(mapNameSParts, map.Track_Name)) return false;
        if (MatchStringAny(mapNameExcludeSParts, map.Track_Name)) return false;
        if (TagsFilter.Length > 0) {
            if (FilterSettings::TagsFilterStrict) {
                for (uint i = 0; i < TagsFilter.Length; i++) {
                    if (map.Tags.Find(TagsFilter[i]) == -1) return false;
                }
            } else {
                bool found = false;
                for (uint i = 0; i < TagsFilter.Length; i++) {
                    if (map.Tags.Find(TagsFilter[i]) != -1) {
                        found = true;
                        break;
                    }
                }
                if (!found) return false;
            }
        }
        if (ExcludeTagsFilter.Length > 0) {
            for (uint i = 0; i < ExcludeTagsFilter.Length; i++) {
                if (map.Tags.Find(ExcludeTagsFilter[i]) != -1) return false;
            }
        }
        // When show only hints, we invert empty HintsFilter check and allow all maps
        if (FilterSettings::ShowOnlyWithHints) {
            if (map.Hints.Length == 0) return false;
        } else if (!isHidden && HintsFilter.Length == 0 && map.Hints.Length > 0) {
            return false;
        }
        if (HintsFilter.Length > 0 && map.Hints.Length > 0) {
            bool matches = false;
            for (uint i = 0; i < map.Hints.Length; i++) {
                if (HintsFilter.Find(int(map.Hints[i])) >= 0) {
                   matches = true;
                   break;
                }
            }
            if (!matches) return false;
        }

        return true;
    }

    void DrawIdRangeFilter(const IdRange &in range, const string &in name) {
        UI::Text(name);
        UI::SameLine();
        bool inRange = UI::TrackedCheckbox("##" + name, FilterSettings::FilterIdRange & range > 0, MarkChangedCB(MarkChanged));
        if (inRange == (FilterSettings::FilterIdRange & range > 0)) return;

        if (inRange)
            FilterSettings::FilterIdRange = IdRange(FilterSettings::FilterIdRange | range);
        else
            FilterSettings::FilterIdRange = IdRange(FilterSettings::FilterIdRange & ~range);
    }

    const int TrackedInputInt(const string &in name, int &in value, bool &out changed, int step = 1) {
        auto ret = UI::InputInt(name, value, step);
        if (ret != value) {
            MarkChanged();
            changed = true;
        } else {
            changed = false;
        }
        return ret;
    }

    const string TrackedInputText(const string &in name, string &in value) {
        bool changed;
        auto ret = UI::InputText(name, value, changed);
        if (changed) MarkChanged();
        return ret;
    }

    void DrawUploadedDateFilter(const string &in label, UploadedDateFilter@ &in filter, const int sz, MarkChangedCB@ cb) {
        UI::SetNextItemWidth(sz);
        if (!filter.success) UI::PushStyleColor(UI::Col::Text, vec4(1.0, 0.3, 0.3, 1.0));
        bool filterChanged;
        filter.valueStr = UI::InputText("##" + label, filter.valueStr, filterChanged);
        if (!filter.success) {
            string msg = "Incorrect date format; Expected YYYY-MM-DD (e.g. 2026-01-01). Enter a valid date or clear the field.";
            if (filter.value != -1) msg += "\nUsing previous value of " + Time::FormatString("%Y-%m-%d", filter.value) + " instead.";
            AddSimpleTooltip(msg, 800);
            UI::PopStyleColor();
        } else {
            AddSimpleTooltip("YYYY-MM-DD format (e.g. 2026-01-01). Leave blank to not filter by uploaded date.", 600);
        }

        if (filterChanged) {
            filter.Validate(cb);
        }
    }

    void Draw() {
        const uint LabelSize = uint(130 * UI::GetScale());
        const uint InputsSize = uint(344);
        const uint SecondColumnX = Math::Max(uint(530 * UI::GetScale()), LabelSize + InputsSize);
        const uint DateLabelSize = uint(52 * UI::GetScale()); 
        const uint DateInputSize = uint(nvg::TextBounds("2026-01-01x").x);
        const uint SecondColumnInputSize = Math::Max(InputsSize, LabelSize * 2 + DateLabelSize * 2);
        const uint FramePadding = uint(UI::GetStyleVarVec2(UI::StyleVar::FramePadding).x * UI::GetScale());

        UI::AlignTextToFramePadding();
        {
            UI::FieldName("ID starts with:", 20);
            UI::SetNextItemWidth(80);
            FilterSettings::IdFilter = TrackedInputText("##IdFilter", FilterSettings::IdFilter);

            UI::SameLine();
            UI::Text("|");
            UI::SameLine();
            DrawIdRangeFilter(IdRange::R000_100K, "IDs 0-100k:");
            UI::SameLine();
            UI::Text("|");
            UI::SameLine();
            DrawIdRangeFilter(IdRange::R100_200K, "IDs 100k-200k:");
            UI::SameLine();
            UI::Text("|");
            UI::SameLine();
            DrawIdRangeFilter(IdRange::R200_300K, "IDs 200k-300k:");
            UI::SameLine();
            UI::Text("|");
            UI::SameLine();
            DrawIdRangeFilter(IdRange::R300_400K, "IDs 300k-400k:");
        }

        UI::AlignTextToFramePadding();
        {
            {
                UI::FieldName("Map Name:", LabelSize);
                const auto posPreInput = UI::GetCursorPos();
                UI::SetNextItemWidth(InputsSize - 32);
                FilterSettings::MapNameFilter = TrackedInputText("##MapName", FilterSettings::MapNameFilter);
                UI::SameLine();
                if (FilterSettings::MapNameFilter == "") {
                    const auto posAfterInput = UI::GetCursorPos();
                    UI::SetCursorPos(posPreInput + vec2(FramePadding, 0));
                    UI::Text("\\$666map name filter ...");
                    UI::SetCursorPos(posAfterInput);
                }
                if (UI::ResetButton("×##MapName", FilterSettings::MapNameFilter, "")) {
                    FilterSettings::MapNameFilter = "";
                    MarkChanged();
                }
            }

            UI::SameLine();
            UI::SetCursorPos(vec2(SecondColumnX, UI::GetCursorPos().y));

            {
                UI::FieldName("Exclude Name:", LabelSize);
                const auto posPreInput = UI::GetCursorPos();
                UI::SetNextItemWidth(SecondColumnInputSize / UI::GetScale() - 35 / UI::GetScale());
                FilterSettings::ExcludeMapNameFilter = TrackedInputText("##ExcludeMapName", FilterSettings::ExcludeMapNameFilter);
                UI::SameLine();
                if (FilterSettings::ExcludeMapNameFilter == "") {
                    const auto posAfterInput = UI::GetCursorPos();
                    UI::SetCursorPos(posPreInput + vec2(FramePadding, 0));
                    UI::Text("\\$666exclude map name filter ...");
                    UI::SetCursorPos(posAfterInput);
                }
                if (UI::ResetButton("×##ExcludeMapName", FilterSettings::ExcludeMapNameFilter, "")) {
                    FilterSettings::ExcludeMapNameFilter = "";
                    MarkChanged();
                }
            }
        }

        UI::AlignTextToFramePadding();
        {
            {
                UI::FieldName("Author Name:", LabelSize);
                const auto posPreInput = UI::GetCursorPos();
                UI::SetNextItemWidth(InputsSize - 32);
                FilterSettings::AuthorFilter = TrackedInputText("##Author", FilterSettings::AuthorFilter);
                UI::SameLine();
                if (FilterSettings::AuthorFilter == "") {
                    const auto posAfterInput = UI::GetCursorPos();
                    UI::SetCursorPos(posPreInput + vec2(FramePadding, 0));
                    UI::Text("\\$666author name filter ...");
                    UI::SetCursorPos(posAfterInput);
                }
                if (UI::ResetButton("×##AuthorName", FilterSettings::AuthorFilter, "")) {
                    FilterSettings::AuthorFilter = "";
                    MarkChanged();
                }
                UI::SameLine();
                UI::SetCursorPos(vec2(SecondColumnX, UI::GetCursorPos().y));
            }

            {
                UI::FieldName("AT (seconds):", LabelSize);
                AddSimpleTooltip("Filter by AT length");
                UI::MeasureStart();
                    UI::MeasureStart();
                        UI::FieldName("Min:", DateLabelSize);
                        UI::SetNextItemWidth(DateInputSize);
                        bool lengthFilterMinMsChanged;
                        auto lengthFilterMinMs = TrackedInputInt("##LengthMin", int(FilterSettings::LengthFilterMinMs / 1000), lengthFilterMinMsChanged, 0);
                        if (lengthFilterMinMsChanged) FilterSettings::LengthFilterMinMs = lengthFilterMinMs * 1000;
                        AddSimpleTooltip("Leave at 0 to not filter by max length.");
                    UI::SameLine();
                    auto labelAndInputNoReset = UI::MeasureEnd("LengthMin labelAndInputNoReset: ");
                    if (UI::ResetButton("×##LengthMin", FilterSettings::LengthFilterMinMs, 0)) {
                        FilterSettings::LengthFilterMinMs = 0;
                        MarkChanged();
                    }
                UI::SameLine();
                auto sz = UI::MeasureEnd("Min input:");
                UI::SetCursorPos(UI::GetCursorPos() + vec2(Math::Max(0, SecondColumnInputSize - sz.x - labelAndInputNoReset.x - 30), 0));

                UI::FieldName("Max:", DateLabelSize);
                UI::SetNextItemWidth(DateInputSize);
                bool lengthFilterMaxMsChanged;
                auto lengthFilterMaxMs = TrackedInputInt("##LengthMax", int(FilterSettings::LengthFilterMaxMs / 1000), lengthFilterMaxMsChanged, 0);
                if (lengthFilterMaxMsChanged) FilterSettings::LengthFilterMaxMs = lengthFilterMaxMs * 1000;
                AddSimpleTooltip("Leave at 0 to not filter by max length.");
                UI::SameLine();
                if (UI::ResetButton("×##LengthMax", FilterSettings::LengthFilterMaxMs, 0)) {
                    FilterSettings::LengthFilterMaxMs = 0;
                    MarkChanged();
                }
            }
        }

        if (tagsMultiselectOptions.Length != sortedTagList.Length) {
            tagsMultiselectOptions = {};
            for (uint i = 0; i < sortedTagList.Length; i++) {
                auto tag = sortedTagList[i];
                tagsMultiselectOptions.InsertLast(UI::MultiSelectOption(tag.Name, tag.ID));
            }
        }

        UI::AlignTextToFramePadding();
        {
            UI::BeginField(LabelSize);
                UI::Text("Tags: ");
                UI::SameLine();
                FilterSettings::TagsFilterStrict = UI::TrackedCheckbox("AND", FilterSettings::TagsFilterStrict, MarkChangedCB(MarkChanged));
                AddSimpleTooltip("If checked, map has to include all of the selected tags.\nOtherwise, map must have at least one of the selected tags.", 800);
            UI::EndField();
            UI::SetNextItemWidth(InputsSize - 32);
            UI::DrawMultiselect("##Tags", TagsFilter, tagsMultiselectOptions, tagLookup, "\\$666no tags selected", FilterSettings::TagsFilterStrict ? 3 : 0, MarkChangedCB(this.TagsFilterChanged));

            UI::SameLine();
            UI::SetCursorPos(vec2(SecondColumnX, UI::GetCursorPos().y));

            {
                UI::FieldName("Uploaded:", LabelSize);
                bool fromChanged, beforeChanged;
                UI::MeasureStart();
                    UI::MeasureStart();
                        UI::FieldName("From:", DateLabelSize);
                        DrawUploadedDateFilter("UploadedFrom", UploadedFrom, DateInputSize, MarkChangedCB(this.UploadedFromChanged));
                    UI::SameLine();
                    auto labelAndInputNoReset = UI::MeasureEnd("UploadedFrom labelAndInputNoReset: ");
                    if (UI::ResetButton("×##UploadedFrom", UploadedFrom.valueStr, "")) {
                        UploadedFrom.valueStr = "";
                        UploadedFrom.Validate(MarkChangedCB(this.UploadedFromChanged));
                    }
                UI::SameLine();
                auto sz = UI::MeasureEnd("UploadedFrom input:");
                UI::SetCursorPos(UI::GetCursorPos() + vec2(Math::Max(0, SecondColumnInputSize - sz.x - labelAndInputNoReset.x - 30), 0));

                UI::FieldName("To:", DateLabelSize);
                DrawUploadedDateFilter("UploadedBefore", UploadedBefore, DateInputSize, MarkChangedCB(this.UploadedBeforeChanged));
                UI::SameLine();
                if (UI::ResetButton("×##UploadedBefore", UploadedBefore.valueStr, "")) {
                    UploadedBefore.valueStr = "";
                    UploadedBefore.Validate(MarkChangedCB(this.UploadedBeforeChanged));
                }
            }
        }

        UI::AlignTextToFramePadding();
        {
            UI::FieldName("Exclude Tags: ", LabelSize);
            UI::SetNextItemWidth(InputsSize - 32);
            UI::DrawMultiselect("##ExcludeTags", ExcludeTagsFilter, tagsMultiselectOptions, tagLookup, "\\$666no tags selected", 0, MarkChangedCB(this.ExcludeTagsFilterChanged));

            UI::SameLine();
            UI::SetCursorPos(vec2(SecondColumnX, UI::GetCursorPos().y));

            {
                UI::MultiSelectOption@[] allHints = {
                    UI::MultiSelectOption("Cheated AT", int(MapHint::CheatedAt)),
                    UI::MultiSelectOption("Broken Physics", int(MapHint::BrokenPhysics)),
                };
                string[] lookup = {
                    "Cheated AT",
                    "Broken Physics",
                };
                UI::FieldName("Show excluded \\$aa0(?)\\$fff: ", LabelSize);
                AddSimpleTooltip("Include 'cheated'/'broken', but still possible maps");
                // I genuenly have no clue how to control size of BeginCombo and why offset doesnt scale linearly with UI::GetScale();
                // This makes it look correct at 1 scale, and only slightly off at higher values.
                UI::SetNextItemWidth(SecondColumnInputSize / UI::GetScale() - 35 / UI::GetScale());
                UI::DrawMultiselect("##Hints", HintsFilter, allHints, lookup, FilterSettings::ShowOnlyWithHints ? "-" : "\\$666filtered out", 0, MarkChangedCB(this.HintsFilterChanged));
            }
        }

        UI::AlignTextToFramePadding();
        {
            UI::FieldName("Exclude \\$ff0yellow\\$fff ATs:", 0);
            AddSimpleTooltip("Only show maps that passed \"Author Time Check\" plugin check.\nAlso shows maps where validation replay was submitted", 600);
            FilterSettings::ShouldPassAtCheck = UI::TrackedCheckbox("##shouldPassAtCheck", FilterSettings::ShouldPassAtCheck, MarkChangedCB(MarkChanged));
            UI::SameLine();
            UI::Text("|");
            UI::SameLine();
            UI::FieldName("Only notes:", 0);
            FilterSettings::ShowOnlyNotes = UI::TrackedCheckbox("##onlyWithNotes", FilterSettings::ShowOnlyNotes, MarkChangedCB(MarkChanged));
            AddSimpleTooltip("Only show maps that have community notes", 600);
            UI::SameLine();
            UI::Text("|");
            UI::SameLine();
            UI::FieldName("Only excluded:", 0);
            FilterSettings::ShowOnlyWithHints = UI::TrackedCheckbox("##onlyWithHints", FilterSettings::ShowOnlyWithHints, MarkChangedCB(MarkChanged));
            AddSimpleTooltip("Only show some hidden maps that are still possible", 600);
        }

        // UI::SameLine();
        // ReverseOrder = UI::Checkbox("Reverse Order", ReverseOrder);
    }

    // void DrawBeatenFilters() {
    //     UI::AlignTextToFramePadding();
    //     UI::FieldName("Beaten by: ", 80 * UI::GetScale());
    //     BeatenByFilter = TrackedInputText("##BeatenBy", BeatenByFilter).Trim();
    // }


    // for the ReverseOrder option, but not sure I want to do it this way
    // int TransformIx(int ix) {}

    string[]@ authorSParts = {};
    string[]@ mapNameSParts = {};
    string[]@ mapNameExcludeSParts = {};
    // string[]@ beatenBySParts = {};

    void OnBeforeUpdate() {
        @authorSParts = FilterSettings::AuthorFilter.ToLower().Replace(" ", "*").Split("*");
        @mapNameSParts = FilterSettings::MapNameFilter.ToLower().Replace(" ", "*").Split("*");
        @mapNameExcludeSParts = FilterSettings::ExcludeMapNameFilter.ToLower().Replace(" ", "*").Split("*");
        if (mapNameExcludeSParts.Length == 1 && mapNameExcludeSParts[0] == "") {
            mapNameExcludeSParts.RemoveAt(0);
        }
        // @beatenBySParts = BeatenByFilter.ToLower().Replace(" ", "*").Split("*");
    }

    bool MatchString(string[]@ searchParts, const string &in text) {
        if (searchParts.Length > 0) {
            string rem = text.ToLower();
            int _ix = 0;
            for (uint i = 0; i < searchParts.Length; i++) {
                if (searchParts[i].Length == 0) continue;
                // if (i == 0 && searchParts[i].Length > 0 && !rem.StartsWith(searchParts[i])) {
                //     return false;
                // } else {
                // }
                _ix = rem.IndexOf(searchParts[i]);
                if (_ix < 0) return false;
                rem = rem.SubStr(_ix + searchParts[i].Length);
            }
        }
        return true;
    }

    bool MatchStringAny(string[]@ searchParts, const string &in text) {
        if (searchParts.Length > 0) {
            string rem = text.ToLower();
            int _ix = 0;
            for (uint i = 0; i < searchParts.Length; i++) {
                if (searchParts[i].Length == 0) continue;
                _ix = rem.IndexOf(searchParts[i]);
                if (_ix >= 0) return true;
            }
        }
        return false;
    }
}

enum UnbeatenTableSort {
    TMX_ID, Name, Author_Name, Nb_Players, AT //, Missing_Time
}

class UnbeatenATSorting {
    UnbeatenTableSort order = UnbeatenTableSort::TMX_ID;

    UnbeatenATSorting() {}
    UnbeatenATSorting(const UnbeatenATSorting@ other) {
        order = other.order;
    }

    bool opEquals(const UnbeatenATSorting@ other) {
        return true
            && order == other.order
            ;
    }

    void sort(UnbeatenATMap@[]@ maps) {
        _g_sortingOrder = order;
        maps.Sort(_g_sortingLess);
    }

    void Draw() {

    }
}

UnbeatenTableSort _g_sortingOrder = UnbeatenTableSort::TMX_ID;


bool _g_sortingLess(const UnbeatenATMap@ const &in a, const UnbeatenATMap@ const &in b) {
    if (_g_sortingOrder == UnbeatenTableSort::TMX_ID) {
        return a.TrackID < b.TrackID;
    }
    if (_g_sortingOrder == UnbeatenTableSort::Name) {
        return a.Track_Name < b.Track_Name;
    }
    if (_g_sortingOrder == UnbeatenTableSort::Author_Name) {
        return a._AuthorDisplayName < b._AuthorDisplayName;
    }
    if (_g_sortingOrder == UnbeatenTableSort::Nb_Players) {
        return a.NbPlayers < b.NbPlayers;
    }
    if (_g_sortingOrder == UnbeatenTableSort::AT) {
        return a.AuthorTime < b.AuthorTime;
    }
    return a.TrackID < b.TrackID;
}

int intLess(int a, int b) {
    if (a < b) return -1;
    if (a == b) return 0;
    return 1;
}
int stringLess(const string &in a, const string &in b) {
    if (a < b) return -1;
    if (a == b) return 0;
    return 1;
}

int lastPickedTrackID;

void OnReportMapClicked(UnbeatenATMap@ map) {
    ReportMapDialog::OpenNew(map);
}

class ReportedData {
    string ReportedBy;
    string Reason;

    ReportedData(const string &in reportedBy, const string &in reason) {
        ReportedBy = reportedBy;
        Reason = reason;
    }
}

class ValidationData {
    bool ValidationUploaded;
    string ValidationUrl;

    ValidationData(bool validationUploaded, const string &in validationUrl) {
        ValidationUploaded = validationUploaded;
        ValidationUrl = validationUrl;
    }
}

enum MapHint {
    CheatedAt,
    BrokenPhysics,
}

class RawRow {
    Json::Value@ row;
    dictionary@ keys;

    RawRow(Json::Value@ row, dictionary@ keys) {
        @this.row = row;
        @this.keys = keys;
    }

    int GetData(const string &in name, int _) {
        return GetData(name);
    }
    int GetData(const string &in name, int64 _) {
        return GetData(name);
    }
    float GetData(const string &in name, float _) {
        return GetData(name);
    }
    bool GetData(const string &in name, bool _) {
        return GetData(name);
    }
    string GetData(const string &in name, const string &in _) {
        auto j = GetData(name);
        if (j is null || j.GetType() == Json::Type::Null) return "";
        return j;
    }
    Json::Value@ GetData(const string &in name) {
        return row[int(keys[name])];
    }

    ReportedData@[] GetReportedData() {
        const auto rows = GetData('Reported');
        ReportedData@[] ret = {};
        for (uint i = 0; i < rows.Length; i++) {
            ret.InsertLast(ReportedData(string(rows[i][0]), string(rows[i][1])));
        }
        return ret;
    }

    ValidationData@ GetValidationData() {
        const auto row = GetData('Validation');
        return ValidationData(row[0], row[1]);
    }

    MapHint[] GetHints() {
        const auto rows = GetData('Hints');
        MapHint[] ret = {};
        for (uint i = 0; i < rows.Length; i++) {
            if (rows[i] == "CheatedAt") {
                ret.InsertLast(MapHint::CheatedAt);
            } else if (rows[i] == "BrokenPhysics") {
                ret.InsertLast(MapHint::BrokenPhysics);
            }
        }
        return ret;
    }

    bool HasKey(const string &in name) {
        return keys.Exists(name);
    }
}

class UnbeatenATMap {
    RawRow@ raw;
    int TrackID = -1;
    int AuthorTime = -1;
    int WR = -1;
    int NbPlayers = -1;
    float LastChecked = -1.;
    string TrackUID;
    string Track_Name;
    string AuthorLogin;
    string TagsRaw;
    int[] Tags = {};
    string MapType;
    bool IsHidden = false;
    bool AtSetByPlugin = false;
    int64 UploadedTimestamp = 0;
    string Reason = "";
    ReportedData@[] Reported = {};
    string TagNames;
    int ATBeatenTimestamp;
    string ATBeatenUser;
    ValidationData@ Validation = null;
    MapHint[] Hints = {};
    int FileSize = -1;

    bool hasPlayed = false;
    bool IsBeaten = false;

    UnbeatenATMap(RawRow@ &in rawRow, bool isBeaten = false) {
        @this.raw = rawRow;
        this.IsBeaten = isBeaten;
        PopulateData(this.raw);
    }

    void PopulateData(RawRow@ &in rawRow) {
        try {
            TrackID = rawRow.GetData('TrackID', TrackID);
            TrackUID = rawRow.GetData('TrackUID', TrackUID);
            Track_Name = rawRow.GetData('Track_Name', Track_Name);
            AuthorTime = rawRow.GetData('AuthorTime', AuthorTime);
            ATFormatted = Time::Format(AuthorTime);
            LastChecked = rawRow.GetData('LastChecked', LastChecked);
            AuthorLogin = rawRow.GetData('AuthorLogin', AuthorLogin);
            TagsRaw = rawRow.GetData('Tags', TagsRaw);
            MapType = rawRow.GetData('MapType', MapType);
            SetTags();
            if (S_API_Choice == UnbeatenATsAPI::XertroVs_API) {
                QueueAuthorLoginCache(AuthorLogin);
            } else if (S_API_Choice == UnbeatenATsAPI::Teggots_API) {
                if (rawRow.HasKey('AtSetByPlugin')) AtSetByPlugin = rawRow.GetData('AtSetByPlugin', AtSetByPlugin);
                if (rawRow.HasKey('UploadedTimestamp')) UploadedTimestamp = rawRow.GetData('UploadedTimestamp', UploadedTimestamp);
                if (rawRow.HasKey('FileSize')) FileSize = rawRow.GetData('FileSize', FileSize);
                QueueWsidNameCache(AuthorLogin);
            } else {
                throw("unknown api choice: " + tostring(S_API_Choice));
            }
            PopulateDynamicData(rawRow);
            hasPlayed = HasPlayedTrack(TrackID);
        } catch {
            trace("Failed to parse: " + Json::Write(rawRow.row) + "; exception: " + getExceptionInfo());
            throw(getExceptionInfo());
            // warn("exception parsing tag ID: " + parts[i] + "; exception: " + getExceptionInfo());
        }
    }

    void PopulateDynamicData(RawRow@ rawRow) {
        if (rawRow.HasKey('WR')) WR = rawRow.GetData('WR', WR);
        if (rawRow.HasKey('NbPlayers')) NbPlayers = rawRow.GetData('NbPlayers', NbPlayers);
        if (rawRow.HasKey('Validation')) @Validation = rawRow.GetValidationData();
        if (rawRow.HasKey('Hints')) Hints = rawRow.GetHints();
        if (rawRow.HasKey('Reported')) Reported = rawRow.GetReportedData();
        if (rawRow.HasKey('IsHidden')) IsHidden = rawRow.GetData('IsHidden', IsHidden);
        if (rawRow.HasKey('Reason')) Reason = rawRow.GetData('Reason', Reason);
        if (rawRow.HasKey('IsBeaten')) IsBeaten = rawRow.GetData('IsBeaten', IsBeaten);
        if (IsBeaten) {
            ATBeatenTimestamp = rawRow.GetData('ATBeatenTimestamp', ATBeatenTimestamp);
            if (rawRow.HasKey('ATBeatenUsers')) {
                ATBeatenUser = rawRow.GetData('ATBeatenUsers', ATBeatenUser);
                QueueWsidNameCache(ATBeatenUser);
            }
        }
    }

    void LoadValidationGhost() {
        if (Validation is null || Validation.ValidationUrl == "") return;
        LoadGhostFromUrl(TrackID, Validation.ValidationUrl, Validation.ValidationUrl);
    }

    bool IsTooBigForRoom() {
        return FileSize >= 7693360;
    }

    string CSVHeader() {
        return string::Join(raw.keys.GetKeys(), ",") + "\n";
    }

    string CSVRow() {
        auto rowStr = Json::Write(raw.row);
        return rowStr.SubStr(1, rowStr.Length - 2) + "\n";
    }

    string _AuthorDisplayName;
    string get_AuthorDisplayName() const {
        if (S_API_Choice == UnbeatenATsAPI::XertroVs_API) return GetDisplayNameForLogin(AuthorLogin);
        else if (S_API_Choice == UnbeatenATsAPI::Teggots_API) return GetDisplayNameForWsid(AuthorLogin);
        throw("unknown api choice: " + tostring(S_API_Choice));
        return "";
        // if (_AuthorDisplayName.Length > 0) return _AuthorDisplayName;
        // if (loginCache.HasKey(AuthorLogin)) _AuthorDisplayName = GetDisplayNameForLogin(AuthorLogin);
    }

    string get_ATBeatenUserDisplayName() const {
        return GetDisplayNameForWsid(ATBeatenUser);
    }

    string ATFormatted;

    void SetTags() {
        while (g_TmxTags is null) yield();
        auto parts = TagsRaw.Split(",");
        for (uint i = 0; i < parts.Length; i++) {
            auto item = parts[i];
            if (parts[i].Length == 0) continue;
            int tagId;
            try {
                tagId = Text::ParseInt(parts[i]);
            } catch {
                warn("exception parsing tag ID: " + parts[i] + "; exception: " + getExceptionInfo());
                continue;
            }
            if (i > 0) TagNames += ", ";
            if (tagId >= int(tagLookup.Length)) {
                TagNames += tostring(tagId);
            } else {
                TagNames += tagLookup[tagId];
                Tags.InsertLast(tagId);
            }
            // TagNames.InsertLast(tagLookup[tagId]);
        }
    }

    protected void _OnPlayMap_MarkPlayed() {
        try {
            MarkTrackPlayed(TrackID);
            this.hasPlayed = true;
        } catch {
            NotifyWarning("Failed to mark track as played D:\nException: " + getExceptionInfo());
        }
    }

    void OnClickPlayMapCoro() {
        _OnPlayMap_MarkPlayed();
        GridMode::g_newRecords[TrackUID] = false;
        LoadMapNow(MapMonitor::MapUrl(TrackID));
    }

    void OnClickEditMapCoro() {
        EditMapNow(MapMonitor::MapUrl(TrackID));
    }

    void OnClickPlayTogetherCoro() {
        _OnPlayMap_MarkPlayed();
        Together::SetRoomMap_Async(TrackUID);
    }

    void DrawUnbeatenTableRow(int i) {
        //if (!isBeaten) {
        //    UI::PushStyleColor(UI::Col::TableRowBg, vec4(.161,.631,.502, .7));
        //    UI::PushStyleColor(UI::Col::TableRowBgAlt, vec4(.161,.631,.502, .3));
        //}
        UI::PushStyleVar(UI::StyleVar::FramePadding, vec2(2, 0));
        UI::TableNextRow();

        DrawTableStartCols(i);

        UI::TableNextColumn();
        UI::Text(TagNames);
        AddSimpleTooltip(TagNames);

        DrawATCol();
        DrawWRCols();
        DrawTableEndCols(showHiddenReason: false);

        UI::PopStyleVar();
        //if (!isBeaten) {
        //    UI::PopStyleColor();
        //    UI::PopStyleColor();
        //}
    }

    void RemoveMyCommunityNote() {
        bool success = MapMonitor::RemoveMyCommunityNote(TrackID);
        if (success) NotifySuccess("Successfuly removed note from map " + TrackID);
        else NotifyError("Failed to remove note from map " + TrackID);
    }

    void DrawHiddenUnbeatenTableRow(int i) {
        UI::PushStyleVar(UI::StyleVar::FramePadding, vec2(2, 0));
        UI::TableNextRow();

        DrawTableStartCols(i);

        UI::TableNextColumn();
        UI::Text(TagNames);
        AddSimpleTooltip(TagNames);

        DrawATCol();
        DrawWRCols();

        DrawTableEndCols(showHiddenReason: true);

        UI::PopStyleVar();
    }

    void DrawATCol() {
        UI::TableNextColumn();
        DrawATTime();
    }

    void DrawATTime(bool showButton = true) {
        if (Validation !is null && Validation.ValidationUploaded) {
            if (showButton && Validation.ValidationUrl != "") {
                UI::PushStyleColor(UI::Col::Button, vec4(1.0, 1.0, 1.0, 0.1));
                if (UI::Button("\\$0f0" + Time::Format(AuthorTime) + Icons::Check + "##" + TrackID)) {
                    startnew(CoroutineFunc(this.LoadValidationGhost));
                }
                AddSimpleTooltip("Load AT ghost (you must open the map in solo)", 700);
                UI::PopStyleColor();
            } else {
                UI::Text("\\$0f0" + Time::Format(AuthorTime) + Icons::Check);
            }
            DrawValidationGhostWarning(Validation.ValidationUrl);
        } else if (AtSetByPlugin) {
            UI::Text("\\$ff0" + Time::Format(AuthorTime));
            AddSimpleTooltip("This AT was likely set by a plugin. This doesnt mean AT is impossible/cheated.");
        } else {
            UI::Text(Time::Format(AuthorTime));
        }
    }

    void DrawValidationGhostWarning(const string &in url) {
        if (url != "") {
            AddSimpleTooltip("Author uploaded validation replay proving map was actually driven legit.", 700);
        } else {
            AddSimpleTooltip("Author uploaded validation replay proving map was actually driven legit.\nHowever, they decided to not make ghost public.", 700);
        }
        AddSimpleTooltip("\\$fc0PLEASE NOTE, even though replay was validated using real physics engine:\n* physics could've changed since potentially making map impossible\n* drove replay on previous version of the map and blocked every path other then what they drove in validation.\n* run trackmania in slowmotion to validate\nNonetheless, this is the most accurate check we have at this point, superseding metadata based check.", 700);
    }

    void DrawWRCols() {
        UI::TableNextColumn();
        UI::Text(WR >= 0 ? Time::Format(WR) : "--");

        // missing time
        UI::TableNextColumn();
        UI::Text(WR < 0 ? "--" : Time::Format(WR - AuthorTime));
    }

    void DrawBeatenTableRow(int i) {
        UI::PushStyleVar(UI::StyleVar::FramePadding, vec2(2, 0));
        UI::TableNextRow();

        DrawTableStartCols(i);

        // No need to say AT is set by plugin
        UI::TableNextColumn();
        UI::Text(Time::Format(AuthorTime));

        UI::TableNextColumn();
        UI::Text(WR >= 0 ? Time::Format(WR) : "--");

        // missing time
        UI::TableNextColumn();
        if (ATBeatenUser == g_currentUserUid) {
            UI::Text("\\$1f0" + ATBeatenUserDisplayName);
        } else {
            UI::Text(ATBeatenUserDisplayName);
        }

        DrawTableEndCols(showHiddenReason: false);
        UI::PopStyleVar();
    }

    // 3 cols
    void DrawTableStartCols(int i) {
        UI::TableNextColumn();
        if (Hints.Length > 0 || Reported.Length > 0) {
            if (UI::Button("\\$f60" + Icons::ExclamationTriangle + tostring(i) + "." )){
                if (Reported.Length > 0) {
                    MapNotesDialog::OpenNew(this.Reported);
                }
            };
            if (Hints.Length > 0) {
                AddExcludedTooltip();
            }
            if (Reported.Length > 0) {
                AddReportedTooltip();
            }
        } else {
            UI::Text(tostring(i) + ".");
        }

        UI::TableNextColumn();
        auto btnLab = Icons::Play + " " + TrackID;
        if (lastPickedTrackID == TrackID ? UI::ButtonColored(btnLab, .3) :
            hasPlayed ? UI::ButtonColored(btnLab, S_PlayedMapColor) : UI::Button(btnLab)) {
            lastPickedTrackID = TrackID;
            startnew(CoroutineFunc(OnClickPlayMapCoro));
        }
        AddSimpleTooltip("Load Map " + TrackID + ": " + Track_Name);

        UI::SameLine();
        if (Together::DrawPlayTogetherButton(this, Icons::Play + Icons::BuildingO + "##" + TrackID, false)) {
            if (!IsTooBigForRoom()) {
                AddSimpleTooltip("Play this map in a club room. You must be in a room already.");
            }
        }

        UI::TableNextColumn();
        UI::Text(Track_Name);

        UI::TableNextColumn();
        UI::Text(AuthorDisplayName);
    }

    // 2 cols
    void DrawTableEndCols(bool showHiddenReason) {
        // player count
        UI::TableNextColumn();
        UI::Text(NbPlayers != -1 ? tostring(NbPlayers) : "(?)");
        if (NbPlayers == -1) {
            AddSimpleTooltip("Server refreshes player count only every so often and for some maps it's not even available", 600);
        }

        // links
        UI::TableNextColumn();
        DrawLinkButtons();

        if (showHiddenReason) {
            UI::TableNextColumn();
            UI::Text("\\$f60" + Icons::ExclamationTriangle);
            AddSimpleTooltip(Reason);
        }

        UI::TableNextColumn();
        UI::AlignTextToFramePadding();
        if(UI::BeginMenu("More##" + TrackID)) {
            if (UI::MenuItem("Open full view##" + TrackID)) {
                OpenFullView();
            }
            if (UI::MenuItem("Open on TM.io##" + TrackID)) {
                OpenBrowserURL("https://trackmania.io/#/leaderboard/"+TrackUID+"?utm_source=unbeaten-ats-plugin");
            }
            if (UI::MenuItem("Open on TMX##" + TrackID)) {
                OpenBrowserURL("https://trackmania.exchange/maps/"+TrackID+"?utm_source=unbeaten-ats-plugin");
            }
            if (UI::MenuItem("Copy TMX id##" + TrackID)) {
                IO::SetClipboard(tostring(TrackID));
                Notify("TMX id was copied into clipboard");
            }
            if (UI::MenuItem("Copy UID##" + TrackID)) {
                IO::SetClipboard(TrackUID);
                Notify("Map UID was copied into clipboard");
            }
            if (UI::MenuItem("Open in editor##" + TrackID)) {
                startnew(CoroutineFunc(OnClickEditMapCoro));
            }
            if (S_API_Choice == UnbeatenATsAPI::Teggots_API) {
                if (UI::MenuItem("Upload Validation Replay##" + TrackID)) {
                    OpenBrowserURL("https://map-monitor.teggot.name/static/upload-replay.html?mapId=" + TrackID);
                }
                UI::BeginDisabled(Validation is null || Validation.ValidationUrl == "");
                if (UI::MenuItem("Copy validation ghost URL##" + TrackID)) {
                    IO::SetClipboard(Validation.ValidationUrl);
                    Notify("Validation ghost url was copied into clipboard");
                }
                UI::EndDisabled();
            }
            if (g_isUserTrusted) {
                if (UI::MenuItem("Add/Replace Note##" + TrackID)) {
                    OnReportMapClicked(this);
                }
                if (UI::MenuItem("Remove my Note##" + TrackID)) {
                    startnew(CoroutineFunc(RemoveMyCommunityNote));
                }
            }
            UI::EndMenu();
        }

    }

    void OpenFullView() {
        g_selectedMapUid = TrackUID;
        g_setSelectedTab = "Map Info";
        g_showWindow = true;
    }

    void DrawLinkButtons() {
        // tmx + tm.io
        if (UI::Button("TM.io##" + TrackID)) {
            OpenBrowserURL("https://trackmania.io/#/leaderboard/"+TrackUID+"?utm_source=unbeaten-ats-plugin");
        }
        UI::SameLine();
        if (UI::Button("TMX##" + TrackID)) {
            OpenBrowserURL("https://trackmania.exchange/maps/"+TrackID+"?utm_source=unbeaten-ats-plugin");
        }
    }

    void AddExcludedTooltip() {
        if (UI::IsItemHovered()) {
            string msg = "This map is excluded because: ";
            for (uint j = 0; j < Hints.Length; j++) {
                if (j > 0) msg += ", ";
                switch (Hints[j]) {
                    case MapHint::CheatedAt: {
                        msg += "Cheated At";
                        break;
                    };
                    case MapHint::BrokenPhysics: {
                        msg += "Broken Physics";
                        break;
                    }
                }
            }
            ShowSimpleTooltip(msg, 700);
        }
    }

    void AddReportedTooltip() {
        if (UI::IsItemHovered()) {
            string msg = "This map has community notes:";
            for (uint j = 0; j < Reported.Length; j++) {
                const ReportedData@ rep = Reported[j];
                msg += "\n" + GetDisplayNameForWsid(rep.ReportedBy);
                if (rep.Reason == "") msg += ": <no reason>";
                else msg += ": \"" + rep.Reason + "\"";
            }
            ShowSimpleTooltip(msg, 700);
        }
    }

    void DrawMapInfoStart() {
        UI::AlignTextToFramePadding();
        if (Reported.Length > 0) {
            if (UI::Button("\\$f60" + Icons::ExclamationTriangle)) {
                MapNotesDialog::OpenNew(Reported);
            };
            AddReportedTooltip();
            UI::SameLine();
        }
        UI::Text("Name: " + Track_Name);
        UI::Text("Mapper: " + AuthorDisplayName);
        UI::Text("TMX: " + TrackID);
        if (UploadedTimestamp != 0) {
            auto diff = Math::Ceil((Time::Stamp - UploadedTimestamp) / 60 / 60 / 24) ;
            UI::Text("Uploaded on: " + Time::FormatString("%Y-%m-%d", UploadedTimestamp) + " (~ " + diff + " days ago)");
        }
        UI::Text("Tags: " + TagNames);
        UI::AlignTextToFramePadding();
        UI::Text("AT: ");
        UI::SameLine();
        DrawATTime();
        if (WR > 0)
            UI::Text("WR: " + Time::Format(WR) + " (+"+Time::Format(WR - AuthorTime)+")");
        else
            UI::Text("WR: --");
        if (NbPlayers == -1) {
            UI::Text("# Players: unknown (?)");
            AddSimpleTooltip("Server refreshes player count only every so often and for some maps it's not even available", 600);
        } else {
            UI::Text("# Players: " + NbPlayers);
        }
        if (UI::Button("Play Now")) {
            startnew(CoroutineFunc(OnClickPlayMapCoro));
        }
        UI::SameLine();
        if (UI::ButtonColored("Open in editor", 0.6)) {
            startnew(CoroutineFunc(OnClickEditMapCoro));
        }
   }

   void DrawMapInfoEnd() {
        UI::Separator();
        Together::DrawPlayTogetherButton(this);
        if (IsTooBigForRoom()) {
            UI::SameLine();
            UI::Text("Map file is too big to load into a room (you can still try to load it into a room, but it will probably fail)");
        }

        UI::Separator();
        UI::Text("Links:");
        DrawLinkButtons();
    }
}

dictionary g_loadingGhosts = {};

void LoadGhostFromUrl(const int trackId, const string &in filename, const string &in url) {
    if (g_loadingGhosts.Exists(url)) {
        return;
    }
    Notify("Loading ghost from for " + trackId);
    g_loadingGhosts[url] = true;
    try {
        auto ps = cast<CSmArenaRulesMode>(GetApp().PlaygroundScript);
        auto dfm = ps.DataFileMgr;
        auto gm = ps.GhostMgr;
        auto task = dfm.Ghost_Download(filename, url);
        WaitAndClearTaskLater(task, dfm);
        if (task.HasFailed || !task.HasSucceeded) {
            NotifyError("Failed to download ghost :shrug:");
            g_loadingGhosts.Delete(url);
            return;
        }
        auto instId = gm.Ghost_Add(task.Ghost, true);
        NotifySuccess("Ghost loaded for " + trackId);
    } catch {
        warn("exception loading a ghost; exception: " + getExceptionInfo());
        NotifyError("Loading ghost failed for " + trackId + ".\nProbably because you are not on the map or on a server.");
    }
    g_loadingGhosts.Delete(url);
}

Json::Value@ g_TmxTags = null;
string[] tagLookup;
TmxTag@[] sortedTagList;

class TmxTag {
    int ID;
    string Name;

    TmxTag(int ID, const string &in Name) {
        this.ID = ID;
        this.Name = Name;
    }
}

void PopulateTmxTags() {
    @g_TmxTags = TMX::GetTmxTags();
    tagLookup.Resize(g_TmxTags.Length + 1);
    for (uint i = 0; i < g_TmxTags.Length; i++) {
        // {Color, ID, Name}
        auto tag = g_TmxTags[i];
        int ix = tag['ID'];
        tagLookup[ix] = tag['Name'];
        sortedTagList.InsertLast(TmxTag(ix, tag['Name']));
    }
    sortedTagList.Sort(_g_compareTmxTags);
}

bool _g_compareTmxTags(const TmxTag@ const &in a, const TmxTag@ const &in b) {
    return a.Name < b.Name;
}
