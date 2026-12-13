#pragma once
// PukeySteamNet -- Native Steam Lobby + ISteamNetworkingMessages P2P Bridge inside PukeyPvPMod.dll
// Uses steam_api64.dll flat C API (Steamworks v164) already loaded by UE5.
// Features:
//   - InitRelayNetworkAccess (Steam Datagram Relay for NAT traversal)
//   - SetGlobalCallback_MessagesSessionRequest -> automatic AcceptSessionWithUser (fixes dropped P2P!)
//   - GameLobbyJoinRequested_t callback + +connect_lobby command-line detection (1-click Steam Invite join!)
//   - ActivateGameOverlayInviteDialog (native Steam Friend Invite Overlay!)
//   - Clipboard copy/paste Lobby ID fallback
//   - SetLobbyMemberData / GetLobbyMemberData for zero-race Lobby profile/ready sync
//   - Channel 7 Reliable + AutoRestartBrokenSession P2P messaging (no conflict with any legacy channel 0 proxy)

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <mutex>
#include <atomic>
#include <unordered_map>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <Windows.h>
#include <mmsystem.h>

namespace PukeySteam
{
    constexpr int kNetChannel = 7;
    constexpr int kSendReliableAutoRestart = 8 | 32; // k_nSteamNetworkingSend_Reliable | k_nSteamNetworkingSend_AutoRestartBrokenSession

    typedef int32_t  HSteamUser;
    typedef uint64_t SteamAPICall_t;
    typedef uint64_t CSteamID64;

    // Oversized opaque buffer for SteamNetworkingIdentity (real size is 136 bytes in Steamworks v164).
    // Always manipulated via Valve's own exported SteamAPI_SteamNetworkingIdentity_* helpers!
    struct alignas(8) SteamNetIdBuf
    {
        uint8_t raw[160];
    };

    // Layout of SteamNetworkingMessage_t header (matches Steamworks SDK x64):
    //   void* m_pData (0)
    //   int32 m_cbSize (8)
    //   HSteamNetConnection m_conn (12)
    //   SteamNetworkingIdentity m_identityPeer (16 .. 151)
    struct SteamNetworkingMessage_t
    {
        void*   m_pData;
        int32_t m_cbSize;
        int32_t m_conn;
        SteamNetIdBuf m_identityPeer;
    };

    // Layout of SteamNetworkingMessagesSessionRequest_t: single field m_identityRemote
    struct SteamNetworkingMessagesSessionRequest_t
    {
        SteamNetIdBuf m_identityRemote;
    };

    struct SteamNetworkingMessagesSessionFailed_t
    {
        uint8_t raw[1024];
    };

#pragma pack(push, 8)
    struct LobbyCreated_t
    {
        int32_t  m_eResult;
        int32_t  m_pad;
        uint64_t m_ulSteamIDLobby;
    };

    struct LobbyEnter_t
    {
        uint64_t m_ulSteamIDLobby;
        uint32_t m_rgfChatPermissions;
        uint32_t m_bLocked;
        uint32_t m_EChatRoomEnterResponse;
        uint32_t m_pad;
    };

    struct GameLobbyJoinRequested_t
    {
        uint64_t m_steamIDLobby;
        uint64_t m_steamIDFriend;
    };

    struct LobbyChatMsg_t
    {
        uint64_t m_ulSteamIDLobby;
        uint64_t m_ulSteamIDUser;
        uint8_t  m_eChatEntryType;
        uint8_t  m_pad[3];
        uint32_t m_iChatID;
    };
#pragma pack(pop)

    // Exact Steamworks SDK CCallbackBase ABI on MSVC x64
    class SteamCallbackBase
    {
    public:
        SteamCallbackBase() : m_nCallbackFlags(0), m_iCallback(0) {}
        virtual void Run(void* pvParam) = 0;
        virtual void Run(void* pvParam, bool bIOFailure, SteamAPICall_t hSteamAPICall) = 0;
        virtual int  GetCallbackSizeBytes() = 0;

        uint8_t m_nCallbackFlags;
        int     m_iCallback;
    };

    // Global function table resolved dynamically from steam_api64.dll
    struct SteamApi
    {
        HMODULE mod = nullptr;
        void* user        = nullptr;
        void* friends     = nullptr;
        void* matchmaking = nullptr;
        void* utils       = nullptr;
        void* netmsg      = nullptr;
        void* netutils    = nullptr;
        void* netsock     = nullptr;

        HSteamUser (*GetHSteamUser)() = nullptr;
        void (*RegisterCallback)(SteamCallbackBase*, int) = nullptr;
        void (*UnregisterCallback)(SteamCallbackBase*) = nullptr;

        uint64_t    (*GetSteamID)(void*) = nullptr;
        void        (*StartVoiceRecording)(void*) = nullptr;
        void        (*StopVoiceRecording)(void*) = nullptr;
        int         (*GetAvailableVoice)(void*, uint32_t*, uint32_t*, uint32_t) = nullptr;
        int         (*GetVoice)(void*, bool, void*, uint32_t, uint32_t*, bool, void*, uint32_t, uint32_t*, uint32_t) = nullptr;
        int         (*DecompressVoice)(void*, const void*, uint32_t, void*, uint32_t, uint32_t*, uint32_t) = nullptr;
        uint32_t    (*GetVoiceOptimalSampleRate)(void*) = nullptr;
        const char* (*GetPersonaName)(void*) = nullptr;
        const char* (*GetFriendPersonaName)(void*, uint64_t) = nullptr;
        void        (*ActivateGameOverlayInviteDialog)(void*, uint64_t) = nullptr;
        void        (*SetInGameVoiceSpeaking)(void*, uint64_t, bool) = nullptr;

        SteamAPICall_t (*CreateLobby)(void*, int, int) = nullptr;
        SteamAPICall_t (*JoinLobby)(void*, uint64_t) = nullptr;
        void           (*LeaveLobby)(void*, uint64_t) = nullptr;
        uint64_t       (*GetLobbyOwner)(void*, uint64_t) = nullptr;
        int            (*GetNumLobbyMembers)(void*, uint64_t) = nullptr;
        uint64_t       (*GetLobbyMemberByIndex)(void*, uint64_t, int) = nullptr;
        bool           (*SetLobbyData)(void*, uint64_t, const char*, const char*) = nullptr;
        const char*    (*GetLobbyData)(void*, uint64_t, const char*) = nullptr;
        void           (*SetLobbyMemberData)(void*, uint64_t, const char*, const char*) = nullptr;
        const char*    (*GetLobbyMemberData)(void*, uint64_t, uint64_t, const char*) = nullptr;
        bool           (*SetLobbyJoinable)(void*, uint64_t, bool) = nullptr;
        bool           (*SendLobbyChatMsg)(void*, uint64_t, const void*, int) = nullptr;
        int            (*GetLobbyChatEntry)(void*, uint64_t, int, uint64_t*, void*, int, int*) = nullptr;
        void           (*NetSockRunCallbacks)(void*) = nullptr;

        bool (*IsAPICallCompleted)(void*, SteamAPICall_t, bool*) = nullptr;
        bool (*GetAPICallResult)(void*, SteamAPICall_t, void*, int, int, bool*) = nullptr;

        int  (*SendMessageToUser)(void*, const void*, const void*, uint32_t, int, int) = nullptr;
        int  (*ReceiveMessagesOnChannel)(void*, int, SteamNetworkingMessage_t**, int) = nullptr;
        bool (*AcceptSessionWithUser)(void*, const void*) = nullptr;
        bool (*CloseSessionWithUser)(void*, const void*) = nullptr;
        void (*ReleaseNetMessage)(SteamNetworkingMessage_t*) = nullptr;

        void     (*IdentityClear)(void*) = nullptr;
        void     (*IdentitySetSteamID64)(void*, uint64_t) = nullptr;
        uint64_t (*IdentityGetSteamID64)(const void*) = nullptr;

        void (*InitRelayNetworkAccess)(void*) = nullptr;
        bool (*SetGlobalCallback_MessagesSessionRequest)(void*, void (*)(SteamNetworkingMessagesSessionRequest_t*)) = nullptr;
        bool (*SetGlobalCallback_MessagesSessionFailed)(void*, void (*)(SteamNetworkingMessagesSessionFailed_t*)) = nullptr;
    };

    class Bridge
    {
    public:
        static Bridge& Instance()
        {
            static Bridge s_inst;
            return s_inst;
        }

        void Init(const std::wstring& runtimeDir, void (*logFn)(const char*))
        {
            m_runtimeDir = runtimeDir;
            m_logFn = logFn;
            CreateDirectoryW(m_runtimeDir.c_str(), nullptr);
            m_statePath    = m_runtimeDir + L"\\steam_state.lua";
            m_stateTmpPath = m_runtimeDir + L"\\steam_state.lua.tmp";
            m_txPath       = m_runtimeDir + L"\\steam_tx.txt";
            m_txProcPath   = m_runtimeDir + L"\\steam_tx.proc";
            m_rxPath       = m_runtimeDir + L"\\steam_rx.txt";

            // Detect +connect_lobby <id> from command line (Steam invite accepted while game closed)
            DetectCmdLineLobby();
            // Clear stale runtime files from previous run
            DeleteFileW(m_txPath.c_str());
            DeleteFileW(m_txProcPath.c_str());
            DeleteFileW(m_rxPath.c_str());
            WriteStateFile();
        }

        void Shutdown()
        {
            StopLocalVoice();
            CloseAllVoicePlayers();
            if (m_api.UnregisterCallback && m_joinCbRegistered)
            {
                m_api.UnregisterCallback(&m_joinCb);
                m_joinCbRegistered = false;
            }
            if (m_api.UnregisterCallback && m_chatCbRegistered)
            {
                m_api.UnregisterCallback(&m_chatCb);
                m_chatCbRegistered = false;
            }
            if (m_api.netutils && m_api.SetGlobalCallback_MessagesSessionRequest)
            {
                m_api.SetGlobalCallback_MessagesSessionRequest(m_api.netutils, nullptr);
            }
            if (m_lobby && m_api.LeaveLobby && m_api.matchmaking)
            {
                m_api.LeaveLobby(m_api.matchmaking, m_lobby);
                m_lobby = 0;
            }
        }

        // Called periodically from PukeyPvPMod::on_update (GameThread / UE4SS tick thread)
        void Tick(bool allowVoicePtt = false)
        {
            ++m_tick;
            // Hardware VK_ESCAPE rising-edge detector (immune to UE/Slate widget focus stealing!)
            bool escDown = allowVoicePtt && IsGameForeground() && ((GetAsyncKeyState(VK_ESCAPE) & 0x8000) != 0);
            if (escDown && !m_escWasDown)
            {
                ++m_escSeq;
                m_stateDirty = true;
            }
            m_escWasDown = escDown;

            if (!m_ready)
            {
                if ((m_tick % 30) == 1)
                {
                    TryResolveSteam();
                }
                if (m_stateDirty)
                {
                    WriteStateFile();
                    m_stateDirty = false;
                }
                return;
            }

            // If a Steam invite arrived while user was on Title screen, keep flag visible for main.cpp
            if (m_api.netsock && m_api.NetSockRunCallbacks)
            {
                m_api.NetSockRunCallbacks(m_api.netsock);
            }
            PollPendingApiCall();
            ProcessTxCommands();
            DrainRxMessages();
            TickVoice(allowVoicePtt);

            // Write state snapshot every 10 ticks (~120-160ms) or immediately when dirty
            if (m_stateDirty || (m_tick % 10) == 0)
            {
                WriteStateFile();
                m_stateDirty = false;
            }
        }

        bool IsInviteAutoEnterPending() const
        {
            return m_inviteAutoEnter.load();
        }

        // Consumed by main.cpp to auto-enter multiplayer when a Steam Invite is accepted on Title screen
        bool ConsumeInviteAutoEnter()
        {
            return m_inviteAutoEnter.exchange(false);
        }

        void OnSessionRequest(SteamNetworkingMessagesSessionRequest_t* req)
        {
            if (!req || !m_api.netmsg || !m_api.AcceptSessionWithUser) return;
            uint64_t peer = m_api.IdentityGetSteamID64 ? m_api.IdentityGetSteamID64(&req->m_identityRemote) : 0;
            bool ok = m_api.AcceptSessionWithUser(m_api.netmsg, &req->m_identityRemote);
            LogFmt("Steam P2P SessionRequest from %llu -> Accept=%d", (unsigned long long)peer, ok ? 1 : 0);
        }

        void OnGameLobbyJoinRequested(GameLobbyJoinRequested_t* ev)
        {
            if (!ev || ev->m_steamIDLobby == 0) return;
            uint64_t lid = ev->m_steamIDLobby;
            LogFmt("Steam GameLobbyJoinRequested! lobby=%llu friend=%llu",
                   (unsigned long long)lid, (unsigned long long)ev->m_steamIDFriend);
            m_pendingInviteLobby = lid;
            m_inviteAutoEnter.store(true);
            DoJoinLobby(lid);
            m_stateDirty = true;
        }

        void OnLobbyChatMsg(LobbyChatMsg_t* ev)
        {
            if (!ev || !m_api.matchmaking || !m_api.GetLobbyChatEntry) return;
            if (ev->m_ulSteamIDLobby != m_lobby) return;
            uint64_t sender = 0;
            int chatType = 0;
            char buf[4096];
            int len = m_api.GetLobbyChatEntry(m_api.matchmaking, ev->m_ulSteamIDLobby, (int)ev->m_iChatID,
                                              &sender, buf, (int)sizeof(buf) - 1, &chatType);
            if (len <= 4 || sender == 0 || sender == m_steamId) return;
            // Voice frame: PKW|<16kHz IMA-ADPCM> (Win32 waveIn) or PKV|<Steam Opus>
            if (std::memcmp(buf, "PKW|", 4) == 0)
            {
                HandleIncomingAdpcmVoice(sender, reinterpret_cast<const uint8_t*>(buf + 4), len - 4);
                return;
            }
            if (std::memcmp(buf, "PKV|", 4) == 0)
            {
                HandleIncomingVoice(sender, reinterpret_cast<const uint8_t*>(buf + 4), len - 4);
                return;
            }
            buf[len] = '\0';
            // Expected wire format: PK6|<targetSteamId_or_0>|<payload>
            if (std::memcmp(buf, "PK6|", 4) != 0) return;
            const char* p1 = buf + 4;
            const char* bar = std::strchr(p1, '|');
            if (!bar) return;
            uint64_t target = strtoull(p1, nullptr, 10);
            if (target != 0 && target != m_steamId) return;
            const char* payload = bar + 1;
            int payLen = len - static_cast<int>(payload - buf);
            if (payLen <= 0) return;

            char hdr[48];
            snprintf(hdr, sizeof(hdr), "%llu\t", (unsigned long long)sender);
            std::string line = hdr;
            line += HexEncode(payload, payLen);
            line.push_back('\n');

            FILE* f = _wfopen(m_rxPath.c_str(), L"ab");
            if (f)
            {
                fwrite(line.data(), 1, line.size(), f);
                fclose(f);
            }
            if (++m_rxCount <= 8 || (m_rxCount % 25) == 0)
            {
                LogFmt("LobbyChat RX #%llu from=%llu bytes=%d", (unsigned long long)m_rxCount, (unsigned long long)sender, payLen);
            }
        }

    private:
        class JoinRequestedCallback : public SteamCallbackBase
        {
        public:
            JoinRequestedCallback() { m_iCallback = 333; } // k_iSteamFriendsCallbacks + 33
            void Run(void* pvParam) override
            {
                Bridge::Instance().OnGameLobbyJoinRequested(static_cast<GameLobbyJoinRequested_t*>(pvParam));
            }
            void Run(void* pvParam, bool, SteamAPICall_t) override
            {
                Bridge::Instance().OnGameLobbyJoinRequested(static_cast<GameLobbyJoinRequested_t*>(pvParam));
            }
            int GetCallbackSizeBytes() override { return static_cast<int>(sizeof(GameLobbyJoinRequested_t)); }
        };

        class LobbyChatMsgCallback : public SteamCallbackBase
        {
        public:
            LobbyChatMsgCallback() { m_iCallback = 507; } // k_iSteamMatchmakingCallbacks + 7
            void Run(void* pvParam) override
            {
                Bridge::Instance().OnLobbyChatMsg(static_cast<LobbyChatMsg_t*>(pvParam));
            }
            void Run(void* pvParam, bool, SteamAPICall_t) override
            {
                Bridge::Instance().OnLobbyChatMsg(static_cast<LobbyChatMsg_t*>(pvParam));
            }
            int GetCallbackSizeBytes() override { return static_cast<int>(sizeof(LobbyChatMsg_t)); }
        };

        static void StaticSessionRequestCb(SteamNetworkingMessagesSessionRequest_t* req)
        {
            Bridge::Instance().OnSessionRequest(req);
        }

        static void StaticSessionFailedCb(SteamNetworkingMessagesSessionFailed_t*)
        {
            Bridge::Instance().LogFmt("Steam P2P SessionFailed callback fired (AutoRestart enabled)");
        }

        void LogFmt(const char* fmt, ...)
        {
            if (!m_logFn) return;
            char buf[512];
            va_list ap;
            va_start(ap, fmt);
            vsnprintf(buf, sizeof(buf), fmt, ap);
            va_end(ap);
            m_logFn(buf);
        }

        static std::string LuaEscape(const std::string& s)
        {
            std::string out;
            out.reserve(s.size() + 8);
            for (unsigned char c : s)
            {
                if (c == '\\') out += "\\\\";
                else if (c == '"') out += "\\\"";
                else if (c == '\n') out += "\\n";
                else if (c == '\r') out += "\\r";
                else if (c < 32) { char b[8]; snprintf(b, sizeof(b), "\\%03u", (unsigned)c); out += b; }
                else out.push_back(static_cast<char>(c));
            }
            return out;
        }

        static std::string HexEncode(const void* data, int len)
        {
            static const char* kHex = "0123456789abcdef";
            const uint8_t* p = static_cast<const uint8_t*>(data);
            std::string out;
            out.reserve(static_cast<size_t>(len) * 2);
            for (int i = 0; i < len; ++i)
            {
                out.push_back(kHex[p[i] >> 4]);
                out.push_back(kHex[p[i] & 0xF]);
            }
            return out;
        }

        static int HexVal(char c)
        {
            if (c >= '0' && c <= '9') return c - '0';
            if (c >= 'a' && c <= 'f') return c - 'a' + 10;
            if (c >= 'A' && c <= 'F') return c - 'A' + 10;
            return -1;
        }

        static std::string HexDecode(const std::string& s)
        {
            std::string out;
            out.reserve(s.size() / 2);
            for (size_t i = 0; i + 1 < s.size(); i += 2)
            {
                int hi = HexVal(s[i]), lo = HexVal(s[i + 1]);
                if (hi < 0 || lo < 0) break;
                out.push_back(static_cast<char>((hi << 4) | lo));
            }
            return out;
        }

        void MakeIdentity(SteamNetIdBuf& id, uint64_t steamId64)
        {
            std::memset(&id, 0, sizeof(id));
            if (m_api.IdentityClear) m_api.IdentityClear(&id);
            if (m_api.IdentitySetSteamID64) m_api.IdentitySetSteamID64(&id, steamId64);
        }

        void DetectCmdLineLobby()
        {
            const wchar_t* cmd = GetCommandLineW();
            if (!cmd) return;
            const wchar_t* pos = wcsstr(cmd, L"+connect_lobby");
            if (!pos) return;
            pos += 14;
            while (*pos == L' ' || *pos == L'\t' || *pos == L'"') ++pos;
            uint64_t lid = _wcstoui64(pos, nullptr, 10);
            if (lid > 0)
            {
                m_pendingInviteLobby = lid;
                m_inviteAutoEnter.store(true);
                LogFmt("Detected +connect_lobby %llu on startup!", (unsigned long long)lid);
            }
        }

        bool TryResolveSteam()
        {
            HMODULE mod = GetModuleHandleW(L"steam_api64.dll");
            if (!mod)
            {
                if (!m_loggedWait) { m_loggedWait = true; LogFmt("Steam waiting: steam_api64.dll not loaded yet"); }
                return false;
            }
            auto gp = [&](const char* name) { return GetProcAddress(mod, name); };

            m_api.mod = mod;
            m_api.GetHSteamUser = (HSteamUser(*)())gp("SteamAPI_GetHSteamUser");
            HSteamUser hUser = m_api.GetHSteamUser ? m_api.GetHSteamUser() : 0;
            if (hUser == 0)
            {
                if (!m_loggedNoUser) { m_loggedNoUser = true; LogFmt("Steam waiting: steam_api64.dll loaded but HSteamUser=0 (launch via Steam)"); }
                return false;
            }

            auto fnUser    = (void* (*)())gp("SteamAPI_SteamUser_v023");
            auto fnFriends = (void* (*)())gp("SteamAPI_SteamFriends_v018");
            auto fnMM      = (void* (*)())gp("SteamAPI_SteamMatchmaking_v009");
            auto fnUtils   = (void* (*)())gp("SteamAPI_SteamUtils_v010");
            auto fnNetMsg  = (void* (*)())gp("SteamAPI_SteamNetworkingMessages_SteamAPI_v002");
            auto fnNetUtil = (void* (*)())gp("SteamAPI_SteamNetworkingUtils_SteamAPI_v004");
            auto fnNetSock = (void* (*)())gp("SteamAPI_SteamNetworkingSockets_SteamAPI_v012");
            if (!fnUser || !fnMM || !fnUtils || !fnNetMsg) return false;

            m_api.user        = fnUser();
            m_api.friends     = fnFriends ? fnFriends() : nullptr;
            m_api.matchmaking = fnMM();
            m_api.utils       = fnUtils();
            m_api.netmsg      = fnNetMsg();
            m_api.netutils    = fnNetUtil ? fnNetUtil() : nullptr;
            m_api.netsock     = fnNetSock ? fnNetSock() : nullptr;
            if (!m_api.user || !m_api.matchmaking || !m_api.utils || !m_api.netmsg) return false;

            m_api.RegisterCallback   = (void(*)(SteamCallbackBase*, int))gp("SteamAPI_RegisterCallback");
            m_api.UnregisterCallback = (void(*)(SteamCallbackBase*))gp("SteamAPI_UnregisterCallback");

            m_api.GetSteamID                      = (uint64_t(*)(void*))gp("SteamAPI_ISteamUser_GetSteamID");
            m_api.StartVoiceRecording             = (void(*)(void*))gp("SteamAPI_ISteamUser_StartVoiceRecording");
            m_api.StopVoiceRecording              = (void(*)(void*))gp("SteamAPI_ISteamUser_StopVoiceRecording");
            m_api.GetAvailableVoice               = (int(*)(void*, uint32_t*, uint32_t*, uint32_t))gp("SteamAPI_ISteamUser_GetAvailableVoice");
            m_api.GetVoice                        = (int(*)(void*, bool, void*, uint32_t, uint32_t*, bool, void*, uint32_t, uint32_t*, uint32_t))gp("SteamAPI_ISteamUser_GetVoice");
            m_api.DecompressVoice                 = (int(*)(void*, const void*, uint32_t, void*, uint32_t, uint32_t*, uint32_t))gp("SteamAPI_ISteamUser_DecompressVoice");
            m_api.GetVoiceOptimalSampleRate       = (uint32_t(*)(void*))gp("SteamAPI_ISteamUser_GetVoiceOptimalSampleRate");
            m_api.GetPersonaName                  = (const char*(*)(void*))gp("SteamAPI_ISteamFriends_GetPersonaName");
            m_api.GetFriendPersonaName            = (const char*(*)(void*, uint64_t))gp("SteamAPI_ISteamFriends_GetFriendPersonaName");
            m_api.ActivateGameOverlayInviteDialog = (void(*)(void*, uint64_t))gp("SteamAPI_ISteamFriends_ActivateGameOverlayInviteDialog");
            m_api.SetInGameVoiceSpeaking          = (void(*)(void*, uint64_t, bool))gp("SteamAPI_ISteamFriends_SetInGameVoiceSpeaking");

            if (m_api.GetVoiceOptimalSampleRate && m_api.user)
            {
                uint32_t sr = m_api.GetVoiceOptimalSampleRate(m_api.user);
                if (sr >= 11025 && sr <= 48000) m_voiceSampleRate = sr;
            }

            m_api.CreateLobby           = (SteamAPICall_t(*)(void*, int, int))gp("SteamAPI_ISteamMatchmaking_CreateLobby");
            m_api.JoinLobby             = (SteamAPICall_t(*)(void*, uint64_t))gp("SteamAPI_ISteamMatchmaking_JoinLobby");
            m_api.LeaveLobby            = (void(*)(void*, uint64_t))gp("SteamAPI_ISteamMatchmaking_LeaveLobby");
            m_api.GetLobbyOwner         = (uint64_t(*)(void*, uint64_t))gp("SteamAPI_ISteamMatchmaking_GetLobbyOwner");
            m_api.GetNumLobbyMembers    = (int(*)(void*, uint64_t))gp("SteamAPI_ISteamMatchmaking_GetNumLobbyMembers");
            m_api.GetLobbyMemberByIndex = (uint64_t(*)(void*, uint64_t, int))gp("SteamAPI_ISteamMatchmaking_GetLobbyMemberByIndex");
            m_api.SetLobbyData          = (bool(*)(void*, uint64_t, const char*, const char*))gp("SteamAPI_ISteamMatchmaking_SetLobbyData");
            m_api.GetLobbyData          = (const char*(*)(void*, uint64_t, const char*))gp("SteamAPI_ISteamMatchmaking_GetLobbyData");
            m_api.SetLobbyMemberData    = (void(*)(void*, uint64_t, const char*, const char*))gp("SteamAPI_ISteamMatchmaking_SetLobbyMemberData");
            m_api.GetLobbyMemberData    = (const char*(*)(void*, uint64_t, uint64_t, const char*))gp("SteamAPI_ISteamMatchmaking_GetLobbyMemberData");
            m_api.SetLobbyJoinable      = (bool(*)(void*, uint64_t, bool))gp("SteamAPI_ISteamMatchmaking_SetLobbyJoinable");
            m_api.SendLobbyChatMsg      = (bool(*)(void*, uint64_t, const void*, int))gp("SteamAPI_ISteamMatchmaking_SendLobbyChatMsg");
            m_api.GetLobbyChatEntry     = (int(*)(void*, uint64_t, int, uint64_t*, void*, int, int*))gp("SteamAPI_ISteamMatchmaking_GetLobbyChatEntry");
            m_api.NetSockRunCallbacks   = (void(*)(void*))gp("SteamAPI_ISteamNetworkingSockets_RunCallbacks");

            m_api.IsAPICallCompleted = (bool(*)(void*, SteamAPICall_t, bool*))gp("SteamAPI_ISteamUtils_IsAPICallCompleted");
            m_api.GetAPICallResult   = (bool(*)(void*, SteamAPICall_t, void*, int, int, bool*))gp("SteamAPI_ISteamUtils_GetAPICallResult");

            m_api.SendMessageToUser        = (int(*)(void*, const void*, const void*, uint32_t, int, int))gp("SteamAPI_ISteamNetworkingMessages_SendMessageToUser");
            m_api.ReceiveMessagesOnChannel = (int(*)(void*, int, SteamNetworkingMessage_t**, int))gp("SteamAPI_ISteamNetworkingMessages_ReceiveMessagesOnChannel");
            m_api.AcceptSessionWithUser    = (bool(*)(void*, const void*))gp("SteamAPI_ISteamNetworkingMessages_AcceptSessionWithUser");
            m_api.CloseSessionWithUser     = (bool(*)(void*, const void*))gp("SteamAPI_ISteamNetworkingMessages_CloseSessionWithUser");
            m_api.ReleaseNetMessage        = (void(*)(SteamNetworkingMessage_t*))gp("SteamAPI_SteamNetworkingMessage_t_Release");

            m_api.IdentityClear        = (void(*)(void*))gp("SteamAPI_SteamNetworkingIdentity_Clear");
            m_api.IdentitySetSteamID64 = (void(*)(void*, uint64_t))gp("SteamAPI_SteamNetworkingIdentity_SetSteamID64");
            m_api.IdentityGetSteamID64 = (uint64_t(*)(const void*))gp("SteamAPI_SteamNetworkingIdentity_GetSteamID64");

            m_api.InitRelayNetworkAccess                    = (void(*)(void*))gp("SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess");
            m_api.SetGlobalCallback_MessagesSessionRequest  = (bool(*)(void*, void(*)(SteamNetworkingMessagesSessionRequest_t*)))gp("SteamAPI_ISteamNetworkingUtils_SetGlobalCallback_MessagesSessionRequest");
            m_api.SetGlobalCallback_MessagesSessionFailed   = (bool(*)(void*, void(*)(SteamNetworkingMessagesSessionFailed_t*)))gp("SteamAPI_ISteamNetworkingUtils_SetGlobalCallback_MessagesSessionFailed");

            m_steamId = m_api.GetSteamID ? m_api.GetSteamID(m_api.user) : 0;
            if (m_steamId == 0) return false;
            if (m_api.friends && m_api.GetPersonaName)
            {
                const char* p = m_api.GetPersonaName(m_api.friends);
                if (p && *p) m_persona = p;
            }

            // Initialize Steam Datagram Relay & register global P2P session accept callback!
            if (m_api.netutils)
            {
                if (m_api.InitRelayNetworkAccess) m_api.InitRelayNetworkAccess(m_api.netutils);
                if (m_api.SetGlobalCallback_MessagesSessionRequest)
                    m_api.SetGlobalCallback_MessagesSessionRequest(m_api.netutils, &StaticSessionRequestCb);
                if (m_api.SetGlobalCallback_MessagesSessionFailed)
                    m_api.SetGlobalCallback_MessagesSessionFailed(m_api.netutils, &StaticSessionFailedCb);
            }

            // Register Steam Invite callback (333) + Reliable Steam LobbyChat transport callback (507)
            if (m_api.RegisterCallback && !m_joinCbRegistered)
            {
                m_api.RegisterCallback(&m_joinCb, 333);
                m_joinCbRegistered = true;
            }
            if (m_api.RegisterCallback && !m_chatCbRegistered)
            {
                m_api.RegisterCallback(&m_chatCb, 507);
                m_chatCbRegistered = true;
            }

            m_ready = true;
            m_status = "ready";
            m_stateDirty = true;
            LogFmt("Steam initialized! steamId=%llu persona=%s sdr=%d lobbyChat=%d voiceSR=%u",
                   (unsigned long long)m_steamId, m_persona.c_str(), m_api.netutils ? 1 : 0,
                   m_api.SendLobbyChatMsg ? 1 : 0, m_voiceSampleRate);

            // Auto-join pending +connect_lobby invite if launched via Steam invite
            if (m_pendingInviteLobby != 0)
            {
                DoJoinLobby(m_pendingInviteLobby);
            }
            return true;
        }

        void DoCreateLobby(int maxMembers)
        {
            if (!m_api.CreateLobby || !m_api.matchmaking) return;
            if (m_lobby && m_api.LeaveLobby)
            {
                m_api.LeaveLobby(m_api.matchmaking, m_lobby);
                m_lobby = 0;
            }
            if (maxMembers < 2) maxMembers = 2;
            if (maxMembers > 3) maxMembers = 3;
            m_pendingType = PendingType::Create;
            m_pendingCall = m_api.CreateLobby(m_api.matchmaking, 1 /*k_ELobbyTypeFriendsOnly*/, maxMembers);
            m_status = "creating";
            m_lastErr.clear();
            m_stateDirty = true;
            LogFmt("CreateLobby(FriendsOnly, max=%d) call=%llu", maxMembers, (unsigned long long)m_pendingCall);
        }

        void DoJoinLobby(uint64_t lobbyId)
        {
            if (!m_api.JoinLobby || !m_api.matchmaking || lobbyId == 0) return;
            if (m_lobby == lobbyId)
            {
                LogFmt("Already in lobby %llu", (unsigned long long)lobbyId);
                return;
            }
            if (m_lobby && m_api.LeaveLobby)
            {
                m_api.LeaveLobby(m_api.matchmaking, m_lobby);
                m_lobby = 0;
            }
            m_pendingType = PendingType::Join;
            m_pendingCall = m_api.JoinLobby(m_api.matchmaking, lobbyId);
            m_status = "joining";
            m_lastErr.clear();
            m_stateDirty = true;
            LogFmt("JoinLobby(%llu) call=%llu", (unsigned long long)lobbyId, (unsigned long long)m_pendingCall);
        }

        void DoLeaveLobby()
        {
            StopLocalVoice();
            CloseAllVoicePlayers();
            if (m_lobby && m_api.LeaveLobby && m_api.matchmaking)
            {
                // Close P2P sessions with current lobby members cleanly
                if (m_api.GetNumLobbyMembers && m_api.GetLobbyMemberByIndex && m_api.CloseSessionWithUser && m_api.netmsg)
                {
                    int n = m_api.GetNumLobbyMembers(m_api.matchmaking, m_lobby);
                    for (int i = 0; i < n; ++i)
                    {
                        uint64_t mid = m_api.GetLobbyMemberByIndex(m_api.matchmaking, m_lobby, i);
                        if (mid && mid != m_steamId)
                        {
                            SteamNetIdBuf id;
                            MakeIdentity(id, mid);
                            m_api.CloseSessionWithUser(m_api.netmsg, &id);
                        }
                    }
                }
                m_api.LeaveLobby(m_api.matchmaking, m_lobby);
                LogFmt("Left lobby %llu", (unsigned long long)m_lobby);
            }
            m_lobby = 0;
            m_pendingInviteLobby = 0;
            m_status = "ready";
            m_stateDirty = true;
        }

        void ApplyCachedProfileToLobby()
        {
            if (!m_lobby || !m_api.SetLobbyMemberData || !m_api.matchmaking) return;
            char fbuf[16], abuf[16], rbuf[16];
            snprintf(fbuf, sizeof(fbuf), "%d", m_myFrame);
            snprintf(abuf, sizeof(abuf), "%d", m_myArt);
            snprintf(rbuf, sizeof(rbuf), "%d", m_myReady ? 1 : 0);
            m_api.SetLobbyMemberData(m_api.matchmaking, m_lobby, "frame", fbuf);
            m_api.SetLobbyMemberData(m_api.matchmaking, m_lobby, "art",   abuf);
            m_api.SetLobbyMemberData(m_api.matchmaking, m_lobby, "ready", rbuf);
        }

        void ProactivelyAcceptLobbyPeers()
        {
            if (!m_lobby || !m_api.GetNumLobbyMembers || !m_api.GetLobbyMemberByIndex || !m_api.AcceptSessionWithUser || !m_api.netmsg) return;
            int n = m_api.GetNumLobbyMembers(m_api.matchmaking, m_lobby);
            for (int i = 0; i < n; ++i)
            {
                uint64_t mid = m_api.GetLobbyMemberByIndex(m_api.matchmaking, m_lobby, i);
                if (mid && mid != m_steamId)
                {
                    SteamNetIdBuf id;
                    MakeIdentity(id, mid);
                    m_api.AcceptSessionWithUser(m_api.netmsg, &id);
                }
            }
        }

        void PollPendingApiCall()
        {
            if (!m_pendingCall || !m_api.IsAPICallCompleted || !m_api.GetAPICallResult) return;
            bool failed = false;
            if (!m_api.IsAPICallCompleted(m_api.utils, m_pendingCall, &failed)) return;

            if (m_pendingType == PendingType::Create)
            {
                LobbyCreated_t res{};
                bool ioFail = false;
                if (m_api.GetAPICallResult(m_api.utils, m_pendingCall, &res, (int)sizeof(res), 513, &ioFail) && !ioFail && res.m_eResult == 1)
                {
                    m_lobby = res.m_ulSteamIDLobby;
                    m_status = "in_lobby";
                    m_lastErr.clear();
                    if (m_api.SetLobbyData)
                    {
                        m_api.SetLobbyData(m_api.matchmaking, m_lobby, "pukey_pvp", "v6");
                        m_api.SetLobbyData(m_api.matchmaking, m_lobby, "host_name", m_persona.c_str());
                    }
                    ApplyCachedProfileToLobby();
                    LogFmt("Lobby CREATED! id=%llu", (unsigned long long)m_lobby);
                }
                else
                {
                    char b[64];
                    snprintf(b, sizeof(b), "create_failed_%d", res.m_eResult);
                    m_status = "error";
                    m_lastErr = b;
                    LogFmt("Lobby create FAILED result=%d ioFail=%d", res.m_eResult, ioFail ? 1 : 0);
                }
            }
            else if (m_pendingType == PendingType::Join)
            {
                LobbyEnter_t ent{};
                bool ioFail = false;
                if (m_api.GetAPICallResult(m_api.utils, m_pendingCall, &ent, (int)sizeof(ent), 504, &ioFail) && !ioFail && ent.m_EChatRoomEnterResponse == 1)
                {
                    m_lobby = ent.m_ulSteamIDLobby;
                    m_pendingInviteLobby = 0;
                    m_status = "in_lobby";
                    m_lastErr.clear();
                    ApplyCachedProfileToLobby();
                    ProactivelyAcceptLobbyPeers();
                    LogFmt("Lobby JOINED! id=%llu", (unsigned long long)m_lobby);
                }
                else
                {
                    char b[64];
                    snprintf(b, sizeof(b), "join_failed_%u", ent.m_EChatRoomEnterResponse);
                    m_status = "error";
                    m_lastErr = b;
                    m_pendingInviteLobby = 0;
                    LogFmt("Lobby join FAILED resp=%u ioFail=%d", ent.m_EChatRoomEnterResponse, ioFail ? 1 : 0);
                }
            }
            m_pendingCall = 0;
            m_pendingType = PendingType::None;
            m_stateDirty = true;
        }

        void CopyTextToClipboard(const std::string& text)
        {
            if (text.empty()) return;
            if (!OpenClipboard(nullptr)) return;
            EmptyClipboard();
            HGLOBAL hMem = GlobalAlloc(GMEM_MOVEABLE, text.size() + 1);
            if (hMem)
            {
                void* p = GlobalLock(hMem);
                if (p)
                {
                    std::memcpy(p, text.c_str(), text.size() + 1);
                    GlobalUnlock(hMem);
                    SetClipboardData(CF_TEXT, hMem);
                }
            }
            CloseClipboard();
        }

        std::string ReadTextFromClipboard()
        {
            std::string out;
            if (!OpenClipboard(nullptr)) return out;
            HANDLE hData = GetClipboardData(CF_TEXT);
            if (hData)
            {
                const char* p = static_cast<const char*>(GlobalLock(hData));
                if (p)
                {
                    out.assign(p);
                    GlobalUnlock(hData);
                }
            }
            CloseClipboard();
            return out;
        }

        void SendBytesToPeer(uint64_t toSteamId, const std::string& payload)
        {
            if (payload.empty() || !m_lobby) return;
            // Primary transport: Steam LobbyChatMsg (guaranteed TCP via Valve backend, 0ms NAT/SDR handshake!)
            if (m_api.SendLobbyChatMsg && m_api.matchmaking && payload.size() < 3900)
            {
                char hdr[48];
                snprintf(hdr, sizeof(hdr), "PK6|%llu|", (unsigned long long)toSteamId);
                std::string frame = hdr;
                frame += payload;
                bool ok = m_api.SendLobbyChatMsg(m_api.matchmaking, m_lobby, frame.data(), (int)frame.size());
                if (++m_txCount <= 8 || !ok || (m_txCount % 25) == 0)
                {
                    LogFmt("LobbyChat TX #%llu to=%llu bytes=%u ok=%d",
                           (unsigned long long)m_txCount, (unsigned long long)toSteamId, (unsigned)payload.size(), ok ? 1 : 0);
                }
                if (ok) return;
            }
            // Fallback: SteamNetworkingMessages P2P
            if (!toSteamId || toSteamId == m_steamId || !m_api.SendMessageToUser || !m_api.netmsg) return;
            SteamNetIdBuf id;
            MakeIdentity(id, toSteamId);
            int r = m_api.SendMessageToUser(m_api.netmsg, &id, payload.data(), (uint32_t)payload.size(),
                                            kSendReliableAutoRestart, kNetChannel);
            LogFmt("P2P fallback SendMessageToUser to=%llu len=%u -> %d",
                   (unsigned long long)toSteamId, (unsigned)payload.size(), r);
        }

        void HandleTxLine(std::string line)
        {
            while (!line.empty() && (line.back() == '\r' || line.back() == '\n')) line.pop_back();
            if (line.empty()) return;

            size_t p1 = line.find('|');
            std::string cmd  = (p1 == std::string::npos) ? line : line.substr(0, p1);
            std::string rest = (p1 == std::string::npos) ? ""   : line.substr(p1 + 1);

            if (cmd == "host")
            {
                DoCreateLobby(3);
            }
            else if (cmd == "join")
            {
                uint64_t lid = strtoull(rest.c_str(), nullptr, 10);
                if (lid) DoJoinLobby(lid);
            }
            else if (cmd == "join_clip")
            {
                std::string clip = ReadTextFromClipboard();
                // Extract first contiguous 15-20 digit number from clipboard (tolerant of spaces/prefix)
                std::string digits;
                for (char c : clip)
                {
                    if (c >= '0' && c <= '9') digits.push_back(c);
                    else if (!digits.empty() && digits.size() >= 15) break;
                    else if (!digits.empty()) digits.clear();
                }
                uint64_t lid = digits.size() >= 15 ? strtoull(digits.c_str(), nullptr, 10) : 0;
                if (lid)
                {
                    DoJoinLobby(lid);
                }
                else
                {
                    m_lastErr = "clipboard_no_lobby_id";
                    m_stateDirty = true;
                    LogFmt("join_clip: no valid lobby ID in clipboard");
                }
            }
            else if (cmd == "copy_lobby")
            {
                if (m_lobby)
                {
                    char b[64];
                    snprintf(b, sizeof(b), "%llu", (unsigned long long)m_lobby);
                    CopyTextToClipboard(b);
                    LogFmt("Copied lobby ID %s to clipboard", b);
                }
            }
            else if (cmd == "leave")
            {
                DoLeaveLobby();
            }
            else if (cmd == "invite")
            {
                if (m_lobby && m_api.friends && m_api.ActivateGameOverlayInviteDialog)
                {
                    m_api.ActivateGameOverlayInviteDialog(m_api.friends, m_lobby);
                    LogFmt("Opened Steam Invite Overlay for lobby %llu", (unsigned long long)m_lobby);
                }
            }
            else if (cmd == "profile")
            {
                int fr = 1, ar = 1, rd = 0;
                if (sscanf_s(rest.c_str(), "%d|%d|%d", &fr, &ar, &rd) >= 2)
                {
                    m_myFrame = fr;
                    m_myArt   = ar;
                    m_myReady = (rd != 0);
                    ApplyCachedProfileToLobby();
                    m_stateDirty = true;
                }
            }
            else if (cmd == "joinable")
            {
                if (m_lobby && m_api.SetLobbyJoinable && m_api.matchmaking)
                {
                    bool j = (rest == "1" || rest == "true");
                    m_api.SetLobbyJoinable(m_api.matchmaking, m_lobby, j);
                }
            }
            else if (cmd == "send")
            {
                size_t p2 = rest.find('|');
                if (p2 != std::string::npos)
                {
                    uint64_t to = strtoull(rest.substr(0, p2).c_str(), nullptr, 10);
                    std::string payload = HexDecode(rest.substr(p2 + 1));
                    SendBytesToPeer(to, payload);
                }
            }
            else if (cmd == "bcast")
            {
                std::string payload = HexDecode(rest);
                if (m_lobby && !payload.empty())
                {
                    // target=0 broadcasts once via Steam LobbyChat to every other member in the lobby!
                    SendBytesToPeer(0, payload);
                }
            }
            else if (cmd == "voice_test")
            {
                // Synthesize a brief 160ms soft 440Hz beep & send through the exact ADPCM voice pipeline!
                std::vector<int16_t> beep(kCapChunkSamples, 0);
                for (uint32_t i = 0; i < kCapChunkSamples; ++i)
                {
                    double env = (i < 160) ? (i / 160.0) : ((i > kCapChunkSamples - 240) ? ((kCapChunkSamples - i) / 240.0) : 1.0);
                    double ph = 6.2831853 * 440.0 * (double)i / (double)kAdpcmSampleRate;
                    double s = (ph - 6.2831853 * (int)(ph / 6.2831853)) < 3.1415926 ? 1.0 : -1.0;
                    beep[i] = (int16_t)(s * 2400.0 * env);
                }
                SendPcmChunkAsAdpcm(beep.data(), beep.size());
            }
        }

        void ProcessTxCommands()
        {
            if (GetFileAttributesW(m_txPath.c_str()) == INVALID_FILE_ATTRIBUTES) return;
            DeleteFileW(m_txProcPath.c_str());
            if (!MoveFileExW(m_txPath.c_str(), m_txProcPath.c_str(), MOVEFILE_REPLACE_EXISTING)) return;

            FILE* f = _wfopen(m_txProcPath.c_str(), L"rb");
            if (!f) return;
            std::string all;
            char buf[4096];
            size_t n = 0;
            while ((n = fread(buf, 1, sizeof(buf), f)) > 0) all.append(buf, n);
            fclose(f);
            DeleteFileW(m_txProcPath.c_str());

            size_t pos = 0;
            while (pos < all.size())
            {
                size_t nl = all.find('\n', pos);
                std::string line = (nl == std::string::npos) ? all.substr(pos) : all.substr(pos, nl - pos);
                if (!line.empty()) HandleTxLine(std::move(line));
                if (nl == std::string::npos) break;
                pos = nl + 1;
            }
        }

        void DrainRxMessages()
        {
            if (!m_api.ReceiveMessagesOnChannel || !m_api.netmsg) return;
            SteamNetworkingMessage_t* msgs[32];
            int count = m_api.ReceiveMessagesOnChannel(m_api.netmsg, kNetChannel, msgs, 32);
            if (count <= 0) return;

            std::string chunk;
            for (int i = 0; i < count; ++i)
            {
                SteamNetworkingMessage_t* m = msgs[i];
                if (!m) continue;
                uint64_t from = m_api.IdentityGetSteamID64 ? m_api.IdentityGetSteamID64(&m->m_identityPeer) : 0;
                if (from && m->m_pData && m->m_cbSize > 0)
                {
                    char hdr[48];
                    snprintf(hdr, sizeof(hdr), "%llu\t", (unsigned long long)from);
                    chunk += hdr;
                    chunk += HexEncode(m->m_pData, m->m_cbSize);
                    chunk.push_back('\n');
                }
                if (m_api.ReleaseNetMessage) m_api.ReleaseNetMessage(m);
            }
            if (!chunk.empty())
            {
                FILE* f = _wfopen(m_rxPath.c_str(), L"ab");
                if (f)
                {
                    fwrite(chunk.data(), 1, chunk.size(), f);
                    fclose(f);
                }
            }
        }

        // ============================================================
        //  Press-to-Talk (Hold T) Native Win32 waveIn + 16kHz IMA-ADPCM Voice Chat
        //  (Works on ANY Windows microphone with ZERO Steam Voice Settings dependency!)
        // ============================================================
        static constexpr uint32_t kAdpcmSampleRate = 16000;
        static constexpr uint32_t kCapChunkSamples = 5120; // 320ms @ 16kHz = 10240B PCM -> 2564B ADPCM (3.1 pkt/s, ample 3P LobbyChat headroom)

        static void EncodeImaAdpcm(const int16_t* pcm, size_t nSamples, std::vector<uint8_t>& out)
        {
            static const int kStepTable[89] = {
                7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,80,88,97,107,118,
                130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,724,796,876,963,
                1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,2749,3024,3327,3660,4026,4428,4871,5358,
                5894,6484,7132,7845,8630,9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,
                27086,29794,32767
            };
            static const int kIdxTable[16] = { -1,-1,-1,-1, 2,4,6,8, -1,-1,-1,-1, 2,4,6,8 };

            out.clear();
            if (nSamples < 2) return;
            out.reserve(4 + (nSamples + 1) / 2);
            int pred = pcm[0];
            int idx  = 0;
            // 4-byte header: int16 initial sample + uint8 step index + uint8 reserved
            out.push_back(static_cast<uint8_t>(pred & 0xFF));
            out.push_back(static_cast<uint8_t>((pred >> 8) & 0xFF));
            out.push_back(static_cast<uint8_t>(idx));
            out.push_back(0);

            uint8_t curByte = 0;
            bool highNib = false;
            for (size_t i = 1; i < nSamples; ++i)
            {
                int step = kStepTable[idx];
                int diff = pcm[i] - pred;
                int code = 0;
                if (diff < 0) { code = 8; diff = -diff; }
                int vpdiff = step >> 3;
                if (diff >= step) { code |= 4; diff -= step; vpdiff += step; }
                step >>= 1;
                if (diff >= step) { code |= 2; diff -= step; vpdiff += step; }
                step >>= 1;
                if (diff >= step) { code |= 1; vpdiff += step; }
                if (code & 8) pred -= vpdiff; else pred += vpdiff;
                if (pred > 32767) pred = 32767; else if (pred < -32768) pred = -32768;
                idx += kIdxTable[code];
                if (idx < 0) idx = 0; else if (idx > 88) idx = 88;

                if (!highNib) { curByte = static_cast<uint8_t>(code & 0x0F); highNib = true; }
                else { curByte |= static_cast<uint8_t>((code & 0x0F) << 4); out.push_back(curByte); highNib = false; }
            }
            if (highNib) out.push_back(curByte);
        }

        static void DecodeImaAdpcm(const uint8_t* data, size_t len, std::vector<uint8_t>& outPcm)
        {
            static const int kStepTable[89] = {
                7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,80,88,97,107,118,
                130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,724,796,876,963,
                1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,2749,3024,3327,3660,4026,4428,4871,5358,
                5894,6484,7132,7845,8630,9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,
                27086,29794,32767
            };
            static const int kIdxTable[16] = { -1,-1,-1,-1, 2,4,6,8, -1,-1,-1,-1, 2,4,6,8 };

            outPcm.clear();
            if (len < 5) return;
            int pred = static_cast<int16_t>(data[0] | (data[1] << 8));
            int idx  = data[2];
            if (idx < 0 || idx > 88) idx = 0;

            size_t nNibbles = (len - 4) * 2;
            outPcm.reserve((1 + nNibbles) * 2);
            auto emit = [&](int s) {
                // Smooth 1.35x playback boost + tanh soft limiter (loud & crisp, never harshly clips)
                float f = (static_cast<float>(s) * 1.35f) / 32767.0f;
                int v = static_cast<int>(std::tanh(f) * 32000.0f);
                if (v > 32767) v = 32767; else if (v < -32768) v = -32768;
                outPcm.push_back(static_cast<uint8_t>(v & 0xFF));
                outPcm.push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
            };
            emit(pred);

            for (size_t i = 4; i < len; ++i)
            {
                uint8_t b = data[i];
                for (int pass = 0; pass < 2; ++pass)
                {
                    int code = (pass == 0) ? (b & 0x0F) : ((b >> 4) & 0x0F);
                    int step = kStepTable[idx];
                    int vpdiff = step >> 3;
                    if (code & 4) vpdiff += step;
                    if (code & 2) vpdiff += step >> 1;
                    if (code & 1) vpdiff += step >> 2;
                    if (code & 8) pred -= vpdiff; else pred += vpdiff;
                    if (pred > 32767) pred = 32767; else if (pred < -32768) pred = -32768;
                    idx += kIdxTable[code];
                    if (idx < 0) idx = 0; else if (idx > 88) idx = 88;
                    emit(pred);
                }
            }
        }

        struct VoiceSlot
        {
            WAVEHDR hdr{};
            std::vector<uint8_t> pcm;
            bool prepared = false;
        };

        static constexpr int kVoiceSlots = 16;

        struct PeerVoicePlayer
        {
            HWAVEOUT hwo = nullptr;
            uint32_t sampleRate = kAdpcmSampleRate;
            VoiceSlot slots[kVoiceSlots];
            int nextSlot = 0;
            uint64_t lastRxMs = 0;
        };

        struct CaptureBuf
        {
            WAVEHDR hdr{};
            std::vector<int16_t> pcm;
            bool prepared = false;
        };

        bool IsGameForeground() const
        {
            HWND fg = GetForegroundWindow();
            if (!fg) return false;
            DWORD pid = 0;
            GetWindowThreadProcessId(fg, &pid);
            return pid == GetCurrentProcessId();
        }

        void StartLocalVoice()
        {
            if (m_voiceRecording) return;
            WAVEFORMATEX wfx{};
            wfx.wFormatTag      = WAVE_FORMAT_PCM;
            wfx.nChannels       = 1;
            wfx.nSamplesPerSec  = kAdpcmSampleRate;
            wfx.wBitsPerSample  = 16;
            wfx.nBlockAlign     = 2;
            wfx.nAvgBytesPerSec = kAdpcmSampleRate * 2;
            MMRESULT mr = waveInOpen(&m_hwi, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL);
            if (mr != MMSYSERR_NOERROR || !m_hwi)
            {
                m_hwi = nullptr;
                LogFmt("Voice waveInOpen FAILED mr=%u (devs=%u)", (unsigned)mr, (unsigned)waveInGetNumDevs());
                return;
            }
            for (int i = 0; i < 6; ++i)
            {
                m_capBufs[i].pcm.assign(kCapChunkSamples, 0);
                std::memset(&m_capBufs[i].hdr, 0, sizeof(WAVEHDR));
                m_capBufs[i].hdr.lpData = reinterpret_cast<LPSTR>(m_capBufs[i].pcm.data());
                m_capBufs[i].hdr.dwBufferLength = (DWORD)(kCapChunkSamples * sizeof(int16_t));
                if (waveInPrepareHeader(m_hwi, &m_capBufs[i].hdr, sizeof(WAVEHDR)) == MMSYSERR_NOERROR)
                {
                    m_capBufs[i].prepared = true;
                    waveInAddBuffer(m_hwi, &m_capBufs[i].hdr, sizeof(WAVEHDR));
                }
            }
            waveInStart(m_hwi);
            m_micAgcGain = 3.2f;
            m_silentChunks = 0;
            if (m_api.SetInGameVoiceSpeaking && m_api.friends)
                m_api.SetInGameVoiceSpeaking(m_api.friends, m_steamId, true);
            m_voiceRecording = true;
            m_stateDirty = true;
            LogFmt("Voice PTT ON (Win32 waveIn 16kHz started)");
        }

        void SendPcmChunkAsAdpcm(const int16_t* samples, size_t nSamples)
        {
            if (!m_lobby || !m_api.SendLobbyChatMsg || !m_api.matchmaking || nSamples < 64) return;
            int peak = 0;
            for (size_t i = 0; i < nSamples; ++i)
            {
                int a = samples[i] < 0 ? -samples[i] : samples[i];
                if (a > peak) peak = a;
            }
            // Silence gate: avoid flooding Steam LobbyChat when holding T without speaking
            if (peak < 120)
            {
                if (++m_silentChunks > 1) return;
            }
            else
            {
                m_silentChunks = 0;
            }
            // Adaptive Auto-Gain Control (AGC) + tanh soft-limiter BEFORE ADPCM encode:
            // Boosts quiet Windows microphones up to 7.0x to Discord-level loudness without clipping!
            if (peak > 180)
            {
                float desired = 24500.0f / static_cast<float>(peak);
                if (desired < 1.5f) desired = 1.5f;
                if (desired > 7.0f) desired = 7.0f;
                float alpha = (desired < m_micAgcGain) ? 0.55f : 0.28f;
                m_micAgcGain += (desired - m_micAgcGain) * alpha;
            }
            std::vector<int16_t> boosted(nSamples);
            float gain = m_micAgcGain;
            for (size_t i = 0; i < nSamples; ++i)
            {
                float f = (static_cast<float>(samples[i]) * gain) / 32767.0f;
                int v = static_cast<int>(std::tanh(f) * 31500.0f);
                if (v > 32767) v = 32767; else if (v < -32768) v = -32768;
                boosted[i] = static_cast<int16_t>(v);
            }
            std::vector<uint8_t> adpcm;
            EncodeImaAdpcm(boosted.data(), nSamples, adpcm);
            if (adpcm.empty() || adpcm.size() + 4 > 3950) return;

            std::vector<uint8_t> frame(4 + adpcm.size());
            frame[0] = 'P'; frame[1] = 'K'; frame[2] = 'W'; frame[3] = '|';
            std::memcpy(frame.data() + 4, adpcm.data(), adpcm.size());
            bool ok = m_api.SendLobbyChatMsg(m_api.matchmaking, m_lobby, frame.data(), (int)frame.size());
            if (++m_voiceTxCount <= 6 || !ok || (m_voiceTxCount % 30) == 0)
            {
                LogFmt("Voice TX #%llu samples=%u adpcm=%u peak=%d gain=%.2f ok=%d",
                       (unsigned long long)m_voiceTxCount, (unsigned)nSamples, (unsigned)adpcm.size(), peak, gain, ok ? 1 : 0);
            }
        }

        void PumpCapturedVoice(bool requeue)
        {
            if (!m_hwi) return;
            for (int i = 0; i < 6; ++i)
            {
                CaptureBuf& cb = m_capBufs[i];
                if (cb.prepared && (cb.hdr.dwFlags & WHDR_DONE))
                {
                    size_t nSamp = cb.hdr.dwBytesRecorded / sizeof(int16_t);
                    if (nSamp >= 160)
                    {
                        SendPcmChunkAsAdpcm(cb.pcm.data(), nSamp);
                    }
                    if (requeue)
                    {
                        cb.hdr.dwBytesRecorded = 0;
                        cb.hdr.dwFlags &= ~WHDR_DONE;
                        waveInAddBuffer(m_hwi, &cb.hdr, sizeof(WAVEHDR));
                    }
                }
            }
        }

        void StopLocalVoice()
        {
            if (!m_voiceRecording && !m_hwi) return;
            if (m_hwi)
            {
                waveInStop(m_hwi);
                waveInReset(m_hwi);
                PumpCapturedVoice(false);
                for (int i = 0; i < 6; ++i)
                {
                    if (m_capBufs[i].prepared)
                    {
                        waveInUnprepareHeader(m_hwi, &m_capBufs[i].hdr, sizeof(WAVEHDR));
                        m_capBufs[i].prepared = false;
                    }
                }
                waveInClose(m_hwi);
                m_hwi = nullptr;
            }
            if (m_api.SetInGameVoiceSpeaking && m_api.friends)
                m_api.SetInGameVoiceSpeaking(m_api.friends, m_steamId, false);
            m_voiceRecording = false;
            m_stateDirty = true;
            LogFmt("Voice PTT OFF (Win32 waveIn closed)");
        }

        void ReclaimDoneSlots(PeerVoicePlayer& vp)
        {
            if (!vp.hwo) return;
            for (int i = 0; i < kVoiceSlots; ++i)
            {
                if (vp.slots[i].prepared && (vp.slots[i].hdr.dwFlags & WHDR_DONE))
                {
                    waveOutUnprepareHeader(vp.hwo, &vp.slots[i].hdr, sizeof(WAVEHDR));
                    vp.slots[i].prepared = false;
                }
            }
        }

        void ClosePeerVoicePlayer(PeerVoicePlayer& vp)
        {
            if (!vp.hwo) return;
            waveOutReset(vp.hwo);
            for (int i = 0; i < kVoiceSlots; ++i)
            {
                if (vp.slots[i].prepared)
                {
                    waveOutUnprepareHeader(vp.hwo, &vp.slots[i].hdr, sizeof(WAVEHDR));
                    vp.slots[i].prepared = false;
                }
            }
            waveOutClose(vp.hwo);
            vp.hwo = nullptr;
            vp.nextSlot = 0;
        }

        void CloseAllVoicePlayers()
        {
            for (auto& kv : m_voicePlayers)
            {
                ClosePeerVoicePlayer(kv.second);
            }
            m_voicePlayers.clear();
            m_peerSpeakUntil.clear();
        }

        bool OpenPeerWaveOut(uint64_t sender, PeerVoicePlayer& vp, uint32_t sampleRate)
        {
            WAVEFORMATEX wfx{};
            wfx.wFormatTag      = WAVE_FORMAT_PCM;
            wfx.nChannels       = 1;
            wfx.nSamplesPerSec  = sampleRate;
            wfx.wBitsPerSample  = 16;
            wfx.nBlockAlign     = 2;
            wfx.nAvgBytesPerSec = sampleRate * 2;
            MMRESULT mr = waveOutOpen(&vp.hwo, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL);
            if (mr != MMSYSERR_NOERROR || !vp.hwo)
            {
                vp.hwo = nullptr;
                LogFmt("Voice waveOutOpen failed peer=%llu mr=%u sr=%u", (unsigned long long)sender, (unsigned)mr, sampleRate);
                return false;
            }
            vp.sampleRate = sampleRate;
            waveOutSetVolume(vp.hwo, 0xFFFFFFFF);
            LogFmt("Voice playback opened for peer %llu (%uHz)", (unsigned long long)sender, sampleRate);
            return true;
        }

        void PlayPeerPcm(uint64_t sender, uint32_t sampleRate, std::vector<uint8_t>&& pcmBytes)
        {
            if (pcmBytes.empty()) return;
            uint64_t nowMs = GetTickCount64();
            m_peerSpeakUntil[sender] = nowMs + 700;
            m_stateDirty = true;

            int rxPeak = 0;
            const int16_t* ps = reinterpret_cast<const int16_t*>(pcmBytes.data());
            size_t nS = pcmBytes.size() / 2;
            for (size_t i = 0; i < nS; ++i)
            {
                int a = ps[i] < 0 ? -ps[i] : ps[i];
                if (a > rxPeak) rxPeak = a;
            }

            PeerVoicePlayer& vp = m_voicePlayers[sender];
            vp.lastRxMs = nowMs;
            if (vp.hwo && vp.sampleRate != sampleRate)
            {
                ClosePeerVoicePlayer(vp);
            }
            if (!vp.hwo && !OpenPeerWaveOut(sender, vp, sampleRate)) return;

            ReclaimDoneSlots(vp);
            int slotIdx = -1;
            for (int k = 0; k < kVoiceSlots; ++k)
            {
                int cand = (vp.nextSlot + k) % kVoiceSlots;
                if (!vp.slots[cand].prepared) { slotIdx = cand; break; }
            }
            if (slotIdx < 0)
            {
                // All 16 slots stalled -> self-heal by resetting & reopening waveOut!
                LogFmt("Voice playback stalled for peer %llu -> auto-resetting waveOut!", (unsigned long long)sender);
                ClosePeerVoicePlayer(vp);
                if (!OpenPeerWaveOut(sender, vp, sampleRate)) return;
                slotIdx = 0;
            }
            vp.nextSlot = (slotIdx + 1) % kVoiceSlots;
            VoiceSlot& sl = vp.slots[slotIdx];
            sl.pcm = std::move(pcmBytes);
            std::memset(&sl.hdr, 0, sizeof(WAVEHDR));
            sl.hdr.lpData = reinterpret_cast<LPSTR>(sl.pcm.data());
            sl.hdr.dwBufferLength = (DWORD)sl.pcm.size();
            MMRESULT mrP = waveOutPrepareHeader(vp.hwo, &sl.hdr, sizeof(WAVEHDR));
            MMRESULT mrW = (mrP == MMSYSERR_NOERROR) ? waveOutWrite(vp.hwo, &sl.hdr, sizeof(WAVEHDR)) : mrP;
            if (mrW == MMSYSERR_NOERROR)
            {
                sl.prepared = true;
            }
            else
            {
                LogFmt("Voice waveOutWrite err=%u peer=%llu -> reopening waveOut", (unsigned)mrW, (unsigned long long)sender);
                std::vector<uint8_t> retryPcm = std::move(sl.pcm);
                ClosePeerVoicePlayer(vp);
                if (OpenPeerWaveOut(sender, vp, sampleRate))
                {
                    VoiceSlot& sl0 = vp.slots[0];
                    vp.nextSlot = 1;
                    sl0.pcm = std::move(retryPcm);
                    std::memset(&sl0.hdr, 0, sizeof(WAVEHDR));
                    sl0.hdr.lpData = reinterpret_cast<LPSTR>(sl0.pcm.data());
                    sl0.hdr.dwBufferLength = (DWORD)sl0.pcm.size();
                    if (waveOutPrepareHeader(vp.hwo, &sl0.hdr, sizeof(WAVEHDR)) == MMSYSERR_NOERROR &&
                        waveOutWrite(vp.hwo, &sl0.hdr, sizeof(WAVEHDR)) == MMSYSERR_NOERROR)
                    {
                        sl0.prepared = true;
                    }
                }
            }
            if (++m_voiceRxCount <= 6 || (m_voiceRxCount % 25) == 0)
            {
                LogFmt("Voice RX #%llu from=%llu sr=%u pcmBytes=%u peak=%d",
                       (unsigned long long)m_voiceRxCount, (unsigned long long)sender, sampleRate, (unsigned)sl.pcm.size(), rxPeak);
            }
        }

        void HandleIncomingAdpcmVoice(uint64_t sender, const uint8_t* adpcm, int len)
        {
            if (!adpcm || len < 5) return;
            std::vector<uint8_t> pcm;
            DecodeImaAdpcm(adpcm, (size_t)len, pcm);
            PlayPeerPcm(sender, kAdpcmSampleRate, std::move(pcm));
        }

        void HandleIncomingVoice(uint64_t sender, const uint8_t* compressed, int compLen)
        {
            if (!compressed || compLen <= 0 || !m_api.DecompressVoice || !m_api.user) return;
            uint8_t pcmTmp[32768];
            uint32_t pcmBytes = 0;
            int res = m_api.DecompressVoice(m_api.user, compressed, (uint32_t)compLen,
                                            pcmTmp, (uint32_t)sizeof(pcmTmp), &pcmBytes, m_voiceSampleRate);
            if (res != 0 || pcmBytes == 0) return;
            std::vector<uint8_t> pcm(pcmTmp, pcmTmp + pcmBytes);
            PlayPeerPcm(sender, m_voiceSampleRate, std::move(pcm));
        }

        void TickVoice(bool allowVoicePtt)
        {
            if ((m_tick % 10) == 0)
            {
                uint64_t nowMs = GetTickCount64();
                for (auto& kv : m_voicePlayers)
                {
                    ReclaimDoneSlots(kv.second);
                    // Free idle HWAVEOUT handles after 4s of silence (prevents disconnected peers from starving audio drivers!)
                    if (kv.second.hwo && kv.second.lastRxMs > 0 && (nowMs - kv.second.lastRxMs) > 4000)
                    {
                        ClosePeerVoicePlayer(kv.second);
                    }
                }
            }
            bool wantPtt = allowVoicePtt && m_lobby != 0 && IsGameForeground() && ((GetAsyncKeyState('T') & 0x8000) != 0);
            if (wantPtt)
            {
                if (!m_voiceRecording) StartLocalVoice();
                PumpCapturedVoice(true);
            }
            else if (m_voiceRecording)
            {
                StopLocalVoice();
            }
        }

        void WriteStateFile()
        {
            uint64_t ownerId = 0;
            struct MemberInfo { uint64_t id; std::string name; int frame; int art; bool ready; };
            std::vector<MemberInfo> members;

            if (m_ready && m_lobby && m_api.matchmaking && m_api.GetNumLobbyMembers && m_api.GetLobbyMemberByIndex)
            {
                ownerId = m_api.GetLobbyOwner ? m_api.GetLobbyOwner(m_api.matchmaking, m_lobby) : 0;
                int n = m_api.GetNumLobbyMembers(m_api.matchmaking, m_lobby);
                if (n > 8) n = 8;
                for (int i = 0; i < n; ++i)
                {
                    uint64_t mid = m_api.GetLobbyMemberByIndex(m_api.matchmaking, m_lobby, i);
                    if (!mid) continue;
                    MemberInfo mi{};
                    mi.id = mid;
                    if (mid == m_steamId)
                    {
                        mi.name = m_persona;
                    }
                    else if (m_api.friends && m_api.GetFriendPersonaName)
                    {
                        const char* fn = m_api.GetFriendPersonaName(m_api.friends, mid);
                        mi.name = (fn && *fn) ? fn : "Steam好友";
                    }
                    else
                    {
                        mi.name = "Steam好友";
                    }
                    mi.frame = 1;
                    mi.art   = 1;
                    mi.ready = false;
                    if (m_api.GetLobbyMemberData)
                    {
                        const char* sf = m_api.GetLobbyMemberData(m_api.matchmaking, m_lobby, mid, "frame");
                        const char* sa = m_api.GetLobbyMemberData(m_api.matchmaking, m_lobby, mid, "art");
                        const char* sr = m_api.GetLobbyMemberData(m_api.matchmaking, m_lobby, mid, "ready");
                        if (sf && *sf) mi.frame = atoi(sf);
                        if (sa && *sa) mi.art   = atoi(sa);
                        if (sr && *sr) mi.ready = (atoi(sr) != 0);
                    }
                    if (mi.frame < 1 || mi.frame > 3) mi.frame = 1;
                    if (mi.art < 1 || mi.art > 5) mi.art = 1;
                    members.push_back(std::move(mi));
                }

                // Proactively accept P2P sessions whenever lobby membership changes
                if (members.size() != m_lastMemberCount)
                {
                    m_lastMemberCount = members.size();
                    ProactivelyAcceptLobbyPeers();
                }
            }
            else
            {
                m_lastMemberCount = 0;
            }

            std::string lua;
            lua.reserve(1024);
            char buf[256];
            lua += "return {\n";
            snprintf(buf, sizeof(buf), "  ready = %s,\n", m_ready ? "true" : "false");
            lua += buf;
            snprintf(buf, sizeof(buf), "  steamId = \"%llu\",\n", (unsigned long long)m_steamId);
            lua += buf;
            lua += "  persona = \"" + LuaEscape(m_persona) + "\",\n";
            if (m_lobby)
                snprintf(buf, sizeof(buf), "  lobbyId = \"%llu\",\n", (unsigned long long)m_lobby);
            else
                snprintf(buf, sizeof(buf), "  lobbyId = \"\",\n");
            lua += buf;
            if (ownerId)
                snprintf(buf, sizeof(buf), "  ownerId = \"%llu\",\n", (unsigned long long)ownerId);
            else
                snprintf(buf, sizeof(buf), "  ownerId = \"\",\n");
            lua += buf;
            snprintf(buf, sizeof(buf), "  isHost = %s,\n", (m_lobby && ownerId == m_steamId) ? "true" : "false");
            lua += buf;
            snprintf(buf, sizeof(buf), "  selfTalking = %s,\n", m_voiceRecording ? "true" : "false");
            lua += buf;
            snprintf(buf, sizeof(buf), "  escSeq = %u,\n", (unsigned)m_escSeq);
            lua += buf;
            uint64_t nowMs = GetTickCount64();
            lua += "  speakingIds = {\n";
            for (const auto& kv : m_peerSpeakUntil)
            {
                if (kv.second > nowMs)
                {
                    snprintf(buf, sizeof(buf), "    [\"%llu\"] = true,\n", (unsigned long long)kv.first);
                    lua += buf;
                }
            }
            lua += "  },\n";
            lua += "  status = \"" + LuaEscape(m_status) + "\",\n";
            lua += "  lastErr = \"" + LuaEscape(m_lastErr) + "\",\n";
            lua += "  members = {\n";
            for (const auto& m : members)
            {
                snprintf(buf, sizeof(buf), "    { id = \"%llu\", name = \"%s\", frame = %d, art = %d, ready = %s },\n",
                         (unsigned long long)m.id, LuaEscape(m.name).c_str(), m.frame, m.art, m.ready ? "true" : "false");
                lua += buf;
            }
            lua += "  },\n";
            lua += "}\n";

            FILE* f = _wfopen(m_stateTmpPath.c_str(), L"wb");
            if (f)
            {
                fwrite(lua.data(), 1, lua.size(), f);
                fclose(f);
                MoveFileExW(m_stateTmpPath.c_str(), m_statePath.c_str(), MOVEFILE_REPLACE_EXISTING);
            }
        }

        enum class PendingType { None, Create, Join };

        SteamApi m_api{};
        JoinRequestedCallback m_joinCb{};
        LobbyChatMsgCallback  m_chatCb{};
        bool m_joinCbRegistered = false;
        bool m_chatCbRegistered = false;
        uint64_t m_txCount = 0;
        uint64_t m_rxCount = 0;

        // Voice PTT & playback state + hardware ESC sequence
        uint32_t m_voiceSampleRate = 24000;
        bool     m_voiceRecording = false;
        float    m_micAgcGain = 3.2f;
        int      m_silentChunks = 0;
        bool     m_escWasDown = false;
        uint32_t m_escSeq = 0;
        HWAVEIN  m_hwi = nullptr;
        CaptureBuf m_capBufs[6];
        uint64_t m_voiceTxCount = 0;
        uint64_t m_voiceRxCount = 0;
        std::unordered_map<uint64_t, PeerVoicePlayer> m_voicePlayers;
        std::unordered_map<uint64_t, uint64_t>        m_peerSpeakUntil;

        std::wstring m_runtimeDir;
        std::wstring m_statePath, m_stateTmpPath, m_txPath, m_txProcPath, m_rxPath;
        void (*m_logFn)(const char*) = nullptr;

        uint64_t m_tick = 0;
        bool     m_ready = false;
        bool     m_stateDirty = true;
        uint64_t m_steamId = 0;
        std::string m_persona = "玩家";
        uint64_t m_lobby = 0;
        uint64_t m_pendingInviteLobby = 0;
        std::atomic<bool> m_inviteAutoEnter{false};
        SteamAPICall_t m_pendingCall = 0;
        PendingType m_pendingType = PendingType::None;
        std::string m_status = "init";
        std::string m_lastErr;

        int  m_myFrame = 1;
        int  m_myArt   = 1;
        bool m_myReady = false;
        size_t m_lastMemberCount = 0;
        bool m_loggedWait = false;
        bool m_loggedNoUser = false;
    };
}
