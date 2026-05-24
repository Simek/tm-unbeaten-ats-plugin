bool UserHasPermissions = false;

string g_currentUserUid = "";

void Main() {
    UserHasPermissions = Permissions::PlayLocalMap();
    if (!UserHasPermissions) {
        NotifyWarning("This plugin requires permission to play local maps");
        return;
    }
    if (S_API_Choice == UnbeatenATsAPI::Teggots_API) {
        CrowdSource::InstallHook();
    }
    startnew(LoadPlayedTracks);
    startnew(PopulateTmxTags);
    startnew(GetAuthorLoginLoop);
    startnew(GetWsidLoop);
    startnew(MapMonitorCheckIfUserIsTrusted);
    startnew(GridMode::UpdateGridModeLoop);
    startnew(GridMode::RestoreGrid);
    startnew(Image::Downloader::Run);
    startnew(UpdateCurrentMapUid);
    g_currentUserUid = NadeoServices::GetAccountID();
}

void OnDestroyed() { Unload(); }
void OnDisabled() { Unload(); }
void Unload() {
     CrowdSource::UninstallHook();
}

void MapMonitorCheckIfUserIsTrusted() {
    if (S_API_Choice == UnbeatenATsAPI::Teggots_API) {
        g_isUserTrusted = MapMonitor::IsUserTrusted();
    } else {
        g_isUserTrusted = false;
    }
}

void Render() {
    if (!UserHasPermissions) return;

    if (GridMode::g_currentGrid !is null) {
       GridMode::g_currentGrid.Draw(isFullGrid: false);
       GridMode::g_currentGrid.DrawChat();
       GridMode::g_currentGrid.DrawPlayers();
    }
}

void RenderInterface() {
    if (!UserHasPermissions) return;
    UI_Main_Render();

    if (GridMode::g_currentGrid !is null) {
       GridMode::g_currentGrid.Draw(isFullGrid: true);
    }
}

/** Render function called every frame intended only for menu items in `UI`. */
void RenderMenu() {
    if (UI::MenuItem(MenuTitle, "", g_showWindow)) {
        g_showWindow = !g_showWindow;
    }
}

void AwaitReturnToMenu() {
    auto app = cast<CTrackMania>(GetApp());
    // app.BackToMainMenu();
    while (app.Switcher.ModuleStack.Length == 0 || cast<CTrackManiaMenus>(app.Switcher.ModuleStack[0]) is null) {
        yield();
    }
    while (!app.ManiaTitleControlScriptAPI.IsReady) {
        yield();
    }
}



shared void Notify(const string &in msg) {
    UI::ShowNotification(Meta::ExecutingPlugin().Name, msg);
    trace("Notified: " + msg);
}

shared void NotifySuccess(const string &in msg) {
    UI::ShowNotification(Meta::ExecutingPlugin().Name, msg, vec4(.4, .7, .1, .3), 10000);
    trace("Notified: " + msg);
}

shared void NotifyError(const string &in msg) {
    warn(msg);
    UI::ShowNotification(Meta::ExecutingPlugin().Name + ": Error", msg, vec4(.9, .3, .1, .3), 15000);
}

shared void NotifyWarning(const string &in msg) {
    warn(msg);
    UI::ShowNotification(Meta::ExecutingPlugin().Name + ": Warning", msg, vec4(.9, .6, .2, .3), 15000);
}

shared void ShowSimpleTooltip(const string &in msg, const int width = 400) {
    UI::SetNextWindowSize(width, 0, UI::Cond::Appearing);
    UI::BeginTooltip();
    UI::TextWrapped(msg);
    UI::EndTooltip();
}

shared void AddSimpleTooltip(const string &in msg, const int width = 400) {
    if (UI::IsItemHovered()) ShowSimpleTooltip(msg, width);
}
