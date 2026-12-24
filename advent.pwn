// Адвент-календарь для CRMP / SA-MP 0.3.7 (фильтрскрипт)
// Команда: /advent. Плагины не нужны, прогресс хранится в SQLite (scriptfiles/advent.db)
// ВАЖНО: файл должен быть в кодировке Windows-1251
#define FILTERSCRIPT
#include <a_samp>

#define ADV_TEST_DAY    0   // 0 = настоящая дата; 1..31 = тест выбранного дня
#define ADV_CATCH_UP    0   // 1 = можно забирать пропущенные дни
#define ADV_FINAL_NEED  7   // сколько дней нужно для суперприза 31 декабря
#define ADV_FINAL_MONEY 500000

#define DAYS 31
#define RGBA_RED    0xB3121FFF
#define RGBA_DARK   0x0E1A2BF0
#define RGBA_LOCK   0x1F3A5FFF
#define RGBA_GREEN  0x1E8E4AFF
#define RGBA_MISS   0x4A4F57FF
#define RGBA_GOLD   0xFFC83DFF
#define RGBA_SNOW   0xEAF6FFFF

enum { R_MONEY, R_SCORE, R_ARMOUR, R_WEAPON }

// {тип, количество, ID оружия}
new const Rewards[DAYS][3] = {
    {R_MONEY,5000,0},   {R_SCORE,1,0},      {R_ARMOUR,50,0},    {R_MONEY,7000,0},
    {R_WEAPON,50,22},   {R_MONEY,8000,0},   {R_SCORE,2,0},      {R_MONEY,10000,0},
    {R_ARMOUR,100,0},   {R_WEAPON,100,29},  {R_MONEY,12000,0},  {R_SCORE,2,0},
    {R_MONEY,15000,0},  {R_WEAPON,30,25},   {R_MONEY,20000,0},  {R_SCORE,3,0},
    {R_ARMOUR,100,0},   {R_MONEY,22000,0},  {R_WEAPON,120,31},  {R_MONEY,25000,0},
    {R_SCORE,3,0},      {R_MONEY,30000,0},  {R_WEAPON,150,30},  {R_MONEY,35000,0},
    {R_SCORE,5,0},      {R_MONEY,40000,0},  {R_ARMOUR,100,0},   {R_MONEY,50000,0},
    {R_WEAPON,20,34},   {R_MONEY,75000,0},  {R_MONEY,100000,0}
};

new DB:adb;
new Text:gTD[64], gCount;
new PlayerText:pGlow[MAX_PLAYERS];
new PlayerText:pBox[MAX_PLAYERS][DAYS];
new PlayerText:pCap[MAX_PLAYERS][DAYS];
new PlayerText:pNum[MAX_PLAYERS][DAYS];
new PlayerText:pState[MAX_PLAYERS][DAYS];
new PlayerText:pInfo[MAX_PLAYERS];
new PlayerText:pProgress[MAX_PLAYERS];
new bool:pOpen[MAX_PLAYERS];
new bool:pClaimed[MAX_PLAYERS][DAYS];
new pLastClick[MAX_PLAYERS];

stock Today()
{
    #if ADV_TEST_DAY > 0
        return ADV_TEST_DAY;
    #else
        new y, m, d;
        getdate(y, m, d);
        return (m == 12) ? d : 0;
    #endif
}

stock Season()
{
    new y, m, d;
    getdate(y, m, d);
    return y;
}

// ---------- База ----------
stock LoadClaims(playerid)
{
    for (new i; i < DAYS; i++) pClaimed[playerid][i] = false;
    new name[MAX_PLAYER_NAME], q[160];
    GetPlayerName(playerid, name, sizeof name);
    format(q, sizeof q, "SELECT day FROM claims WHERE name='%q' AND season=%d", name, Season());
    new DBResult:r = db_query(adb, q);
    if (db_num_rows(r))
    {
        do
        {
            new d = db_get_field_int(r, 0);
            if (d >= 1 && d <= DAYS) pClaimed[playerid][d - 1] = true;
        }
        while (db_next_row(r));
    }
    db_free_result(r);
}

stock SaveClaim(playerid, day)
{
    new name[MAX_PLAYER_NAME], q[160];
    GetPlayerName(playerid, name, sizeof name);
    format(q, sizeof q, "INSERT OR IGNORE INTO claims VALUES('%q',%d,%d)", name, Season(), day);
    db_free_result(db_query(adb, q));
    pClaimed[playerid][day - 1] = true;
}

stock ClaimCount(playerid)
{
    new c;
    for (new i; i < DAYS; i++) if (pClaimed[playerid][i]) c++;
    return c;
}

// ---------- Награды ----------
stock RewardName(day, dest[], size)
{
    new type = Rewards[day - 1][0], amount = Rewards[day - 1][1];
    switch (type)
    {
        case R_MONEY:  format(dest, size, "%d руб.", amount);
        case R_SCORE:  format(dest, size, "+%d к счёту", amount);
        case R_ARMOUR: format(dest, size, "бронежилет %d", amount);
        case R_WEAPON:
        {
            new gun[32];
            GetWeaponName(Rewards[day - 1][2], gun, sizeof gun);
            format(dest, size, "%s (%d патр.)", gun, amount);
        }
    }
}

stock GiveReward(playerid, day)
{
    new type = Rewards[day - 1][0], amount = Rewards[day - 1][1], weapon = Rewards[day - 1][2];
    // Если в моде есть public Advent_OnReward и он вернул 1, награду выдаёт мод
    if (CallRemoteFunction("Advent_OnReward", "iiii", playerid, type, amount, weapon) == 1) return 1;
    switch (type)
    {
        case R_MONEY:  GivePlayerMoney(playerid, amount);
        case R_SCORE:  SetPlayerScore(playerid, GetPlayerScore(playerid) + amount);
        case R_ARMOUR: SetPlayerArmour(playerid, float(amount));
        case R_WEAPON: GivePlayerWeapon(playerid, weapon, amount);
    }
    return 1;
}

// ---------- Общие текстдравы ----------
stock Text:Box(Float:x, Float:y, Float:w, Float:h, color)
{
    new Text:t = TextDrawCreate(x, y, "LD_SPAC:white");
    TextDrawFont(t, 4);
    TextDrawTextSize(t, w, h);
    TextDrawColor(t, color);
    gTD[gCount++] = t;
    return t;
}

stock Text:Label(Float:x, Float:y, const text[], Float:lx, Float:ly, font, color)
{
    new Text:t = TextDrawCreate(x, y, text);
    TextDrawFont(t, font);
    TextDrawLetterSize(t, lx, ly);
    TextDrawColor(t, color);
    TextDrawAlignment(t, 2);
    TextDrawSetOutline(t, 1);
    gTD[gCount++] = t;
    return t;
}

new Text:gClose;

stock CreateGlobal()
{
    Box(114.0, 92.0, 412.0, 272.0, RGBA_GOLD);    // золотая рамка
    Box(116.0, 94.0, 408.0, 268.0, RGBA_DARK);    // фон
    Box(116.0, 94.0, 408.0, 34.0, RGBA_RED);      // шапка
    Box(116.0, 128.0, 408.0, 2.0, RGBA_GOLD);
    // сугроб и снежинки
    for (new i; i < 17; i++) Box(116.0 + i * 24.0, 128.0, 16.0, 3.0 + float((i * 7) % 5), RGBA_SNOW);
    for (new i; i < 14; i++) Box(132.0 + i * 27.0, 98.0 + float((i * 11) % 24), 2.0, 2.5, 0xFFFFFFAA);
    Label(320.0, 99.0, "АДВЕНТ-КАЛЕНДАРЬ", 0.42, 2.1, 1, RGBA_SNOW);
    Label(320.0, 133.0, "Заходи каждый день и забирай подарки", 0.18, 1.0, 1, RGBA_GOLD);
    Box(125.5, 331.0, 389.0, 24.0, 0x00000099);   // инфо-панель
    gClose = Box(502.0, 100.0, 16.0, 18.0, 0x6E0A12FF);
    TextDrawSetSelectable(gClose, 1);
    Label(510.0, 102.0, "X", 0.28, 1.4, 2, -1);
}

// ---------- Личные текстдравы ----------
stock PlayerText:PBox(playerid, Float:x, Float:y, Float:w, Float:h, color)
{
    new PlayerText:t = CreatePlayerTextDraw(playerid, x, y, "LD_SPAC:white");
    PlayerTextDrawFont(playerid, t, 4);
    PlayerTextDrawTextSize(playerid, t, w, h);
    PlayerTextDrawColor(playerid, t, color);
    return t;
}

stock PlayerText:PLabel(playerid, Float:x, Float:y, const text[], Float:lx, Float:ly, font, color)
{
    new PlayerText:t = CreatePlayerTextDraw(playerid, x, y, text);
    PlayerTextDrawFont(playerid, t, font);
    PlayerTextDrawLetterSize(playerid, t, lx, ly);
    PlayerTextDrawColor(playerid, t, color);
    PlayerTextDrawAlignment(playerid, t, 2);
    PlayerTextDrawSetOutline(playerid, t, 1);
    PlayerTextDrawShow(playerid, t);
    return t;
}

stock CellPos(i, &Float:x, &Float:y)
{
    x = 125.5 + float(i % 8) * 49.0;
    y = 148.0 + float(i / 8) * 45.0;
}

stock Info(playerid, const text[])
{
    PlayerTextDrawSetString(playerid, pInfo[playerid], text);
    return 1;
}

stock DestroyPersonal(playerid)
{
    PlayerTextDrawDestroy(playerid, pGlow[playerid]);
    for (new i; i < DAYS; i++)
    {
        PlayerTextDrawDestroy(playerid, pBox[playerid][i]);
        PlayerTextDrawDestroy(playerid, pCap[playerid][i]);
        PlayerTextDrawDestroy(playerid, pNum[playerid][i]);
        PlayerTextDrawDestroy(playerid, pState[playerid][i]);
    }
    PlayerTextDrawDestroy(playerid, pInfo[playerid]);
    PlayerTextDrawDestroy(playerid, pProgress[playerid]);
}

stock DrawPersonal(playerid)
{
    new today = Today(), Float:x, Float:y, str[64], color, status[16];

    // золотая подсветка сегодняшнего дня (вне декабря прячется)
    CellPos(today > 0 ? today - 1 : 0, x, y);
    pGlow[playerid] = PBox(playerid, x - 2.0, y - 2.0, 50.0, 46.0, RGBA_GOLD);
    if (today > 0) PlayerTextDrawShow(playerid, pGlow[playerid]);

    for (new i; i < DAYS; i++)
    {
        new day = i + 1;
        CellPos(i, x, y);
        if (pClaimed[playerid][i]) color = RGBA_GREEN, status = "ВЗЯТО";
        else if (day == today) color = RGBA_RED, status = "ЗАБРАТЬ";
        else if (day < today && ADV_CATCH_UP) color = RGBA_RED, status = "ДОСТУПНО";
        else if (day < today) color = RGBA_MISS, status = "ПРОПУСК";
        else color = RGBA_LOCK, status = (day == DAYS) ? "СУПЕР" : "ЗАКРЫТО";

        pBox[playerid][i] = PBox(playerid, x, y, 46.0, 42.0, color);
        PlayerTextDrawSetSelectable(playerid, pBox[playerid][i], 1);
        PlayerTextDrawShow(playerid, pBox[playerid][i]);

        pCap[playerid][i] = PBox(playerid, x, y, 46.0, 3.0, RGBA_SNOW);
        PlayerTextDrawShow(playerid, pCap[playerid][i]);

        format(str, sizeof str, "%d", day);
        pNum[playerid][i] = PLabel(playerid, x + 23.0, y + 8.0, str, 0.34, 1.7, 2, -1);
        pState[playerid][i] = PLabel(playerid, x + 23.0, y + 29.0, status, 0.14, 0.8, 1, RGBA_SNOW);
    }

    CellPos(DAYS, x, y); // 32-я клетка: прогресс
    format(str, sizeof str, "%d/%d~n~подарков", ClaimCount(playerid), DAYS);
    pProgress[playerid] = PLabel(playerid, x + 23.0, y + 10.0, str, 0.2, 1.1, 1, RGBA_GOLD);
    pInfo[playerid] = PLabel(playerid, 320.0, 337.0, "Нажми на клетку, чтобы узнать подарок", 0.2, 1.1, 1, -1);
}

stock OpenCalendar(playerid)
{
    if (pOpen[playerid]) return 1;
    LoadClaims(playerid);
    for (new i; i < gCount; i++) TextDrawShowForPlayer(playerid, gTD[i]);
    DrawPersonal(playerid);
    pOpen[playerid] = true;
    SelectTextDraw(playerid, RGBA_GOLD);
    return 1;
}

stock CloseCalendar(playerid)
{
    if (!pOpen[playerid]) return 0;
    pOpen[playerid] = false;
    for (new i; i < gCount; i++) TextDrawHideForPlayer(playerid, gTD[i]);
    DestroyPersonal(playerid);
    CancelSelectTextDraw(playerid);
    return 1;
}

stock ClickDay(playerid, day)
{
    new today = Today(), reward[48], str[128];
    RewardName(day, reward, sizeof reward);

    if (pClaimed[playerid][day - 1])
    {
        format(str, sizeof str, "%d декабря: %s - уже получено", day, reward);
        Info(playerid, str);
        return 1;
    }
    if (!today) return Info(playerid, "Календарь работает только в декабре"), 1;
    if (day > today)
    {
        format(str, sizeof str, "Сюрприз! Откроется %d декабря", day);
        Info(playerid, str);
        PlayerPlaySound(playerid, 1085, 0.0, 0.0, 0.0);
        return 1;
    }
    if (day < today && !ADV_CATCH_UP) return Info(playerid, "Этот день уже пропущен"), 1;

    SaveClaim(playerid, day);
    GiveReward(playerid, day);

    new name[MAX_PLAYER_NAME];
    GetPlayerName(playerid, name, sizeof name);
    format(str, sizeof str, "[Адвент] {FFFFFF}%s открыл %d декабря и получил: %s", name, day, reward);
    SendClientMessageToAll(RGBA_GOLD, str);

    if (day == DAYS && ClaimCount(playerid) >= ADV_FINAL_NEED)
    {
        if (CallRemoteFunction("Advent_OnReward", "iiii", playerid, R_MONEY, ADV_FINAL_MONEY, 0) != 1)
            GivePlayerMoney(playerid, ADV_FINAL_MONEY);
        format(str, sizeof str, "[Адвент] {FFFFFF}%s забрал новогодний СУПЕРПРИЗ!", name);
        SendClientMessageToAll(RGBA_GOLD, str);
    }

    PlayerPlaySound(playerid, 1058, 0.0, 0.0, 0.0);
    GameTextForPlayer(playerid, "~y~ПОДАРОК ОТКРЫТ!", 3000, 3);

    // перерисовка с новым статусом
    DestroyPersonal(playerid);
    DrawPersonal(playerid);
    format(str, sizeof str, "Получено: %s", reward);
    Info(playerid, str);
    return 1;
}

// ---------- Колбэки ----------
public OnFilterScriptInit()
{
    adb = db_open("advent.db");
    db_free_result(db_query(adb, "CREATE TABLE IF NOT EXISTS claims(name TEXT COLLATE NOCASE, season INTEGER, day INTEGER, PRIMARY KEY(name,season,day))"));
    CreateGlobal();
    print("[Advent] Загружен. Команда: /advent");
    return 1;
}

public OnFilterScriptExit()
{
    for (new i; i < MAX_PLAYERS; i++) if (IsPlayerConnected(i)) CloseCalendar(i);
    for (new i; i < gCount; i++) TextDrawDestroy(gTD[i]);
    db_close(adb);
    return 1;
}

public OnPlayerConnect(playerid)
{
    pOpen[playerid] = false;
    pLastClick[playerid] = 0;
    return 1;
}

public OnPlayerDisconnect(playerid, reason)
{
    CloseCalendar(playerid);
    return 1;
}

public OnPlayerDeath(playerid, killerid, reason)
{
    CloseCalendar(playerid);
    return 1;
}

public OnPlayerCommandText(playerid, cmdtext[])
{
    if (!strcmp(cmdtext, "/advent", true))
    {
        new s = GetPlayerState(playerid);
        if (s == PLAYER_STATE_NONE || s == PLAYER_STATE_WASTED || s == PLAYER_STATE_SPECTATING)
            return SendClientMessage(playerid, -1, "Сначала войди в игру"), 1;
        return OpenCalendar(playerid);
    }
    return 0;
}

public OnPlayerClickTextDraw(playerid, Text:clickedid)
{
    if (!pOpen[playerid]) return 0;
    if (clickedid == Text:INVALID_TEXT_DRAW || clickedid == gClose) return CloseCalendar(playerid);
    return 0;
}

public OnPlayerClickPlayerTextDraw(playerid, PlayerText:playertextid)
{
    if (!pOpen[playerid]) return 0;
    for (new i; i < DAYS; i++)
    {
        if (playertextid != pBox[playerid][i]) continue;
        if (GetTickCount() - pLastClick[playerid] < 300) return 1;
        pLastClick[playerid] = GetTickCount();
        return ClickDay(playerid, i + 1);
    }
    return 0;
}
