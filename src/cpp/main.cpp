// PukeyPvPMod v1.0 -- Native C++ UE4SS Mod
// Hooks WB_Title_C::Construct / Destruct natively on the Unreal GameThread to mount
// the "联机模式" entry button cleanly (zero Lua polling, zero flicker, zero duplication,
// survives unlimited return-to-title transitions) and opens LV_Sandbox_MainGame on click.

#include <atomic>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <Windows.h>
#include <mmsystem.h>
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "winmm.lib")

#include <Mod/CppUserModBase.hpp>
#include <DynamicOutput/DynamicOutput.hpp>
#include <Unreal/UObjectGlobals.hpp>
#include <Unreal/UObject.hpp>
#include <Unreal/CoreUObject/UObject/Class.hpp>
#include <Unreal/CoreUObject/UObject/UnrealType.hpp>
#include <Unreal/FString.hpp>
#include <Unreal/FText.hpp>
#include <Unreal/UKismetTextLibrary.hpp>
#include <Unreal/Hooks.hpp>

#include "steam_net.hpp"

using namespace RC;
using namespace RC::Unreal;

namespace
{
    constexpr const char* kDevLogPath      = "";
    constexpr const char* kDevEnteredFlag  = "";
    constexpr const char* kDevAutoFlag     = "";
    constexpr const char* kDevMamboCmdFlag = "";

    std::wstring g_runtimeDir;
    std::wstring g_logPathW;
    std::wstring g_enteredFlagW;
    std::wstring g_mamboCmdFlagW;
    bool         g_hasDevDir = false;

    void InitRuntimePaths()
    {
        if (!g_runtimeDir.empty()) return;
        HMODULE hSelf = nullptr;
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                           reinterpret_cast<LPCWSTR>(&InitRuntimePaths), &hSelf);
        WCHAR buf[MAX_PATH] = {};
        DWORD n = GetModuleFileNameW(hSelf, buf, MAX_PATH);
        std::wstring p(buf, n ? n : 0);
        // ...\Mods\PukeyPvPMod\dlls\main.dll -> strip 3 path segments to reach ...\Mods
        for (int i = 0; i < 3; ++i)
        {
            size_t pos = p.find_last_of(L"\\/");
            if (pos != std::wstring::npos) p = p.substr(0, pos);
        }
        std::wstring pvpModDir = p + L"\\PUKEYPvP";
        CreateDirectoryW(pvpModDir.c_str(), nullptr);
        g_runtimeDir = pvpModDir + L"\\runtime";
        CreateDirectoryW(g_runtimeDir.c_str(), nullptr);
        g_logPathW      = g_runtimeDir + L"\\cppmod.log";
        g_enteredFlagW  = g_runtimeDir + L"\\pvp_entered.txt";
        g_mamboCmdFlagW = g_runtimeDir + L"\\mambo_audio.txt";
        g_hasDevDir = false;
    }

    void LogFile(const char* msg);
    void LogFmt(const char* fmt, ...);

    void StopMamboAudio()
    {
        mciSendStringW(L"stop mambo_bgm", nullptr, 0, nullptr);
        mciSendStringW(L"close mambo_bgm", nullptr, 0, nullptr);
        PlaySoundW(nullptr, nullptr, 0);
    }

    bool ReadAndConsumeFileW(const std::wstring& path, std::string& out)
    {
        FILE* f = _wfopen(path.c_str(), L"rb");
        if (!f) return false;
        char buf[1024] = {};
        size_t n = fread(buf, 1, sizeof(buf) - 1, f);
        fclose(f);
        DeleteFileW(path.c_str());
        out.assign(buf, n);
        return true;
    }

    void PollMamboAudioCmd()
    {
        std::string raw;
        if (!ReadAndConsumeFileW(g_mamboCmdFlagW, raw))
        {
            if (g_hasDevDir)
            {
                FILE* f = nullptr;
                fopen_s(&f, kDevMamboCmdFlag, "rb");
                if (!f) return;
                char buf[1024] = {};
                size_t n = fread(buf, 1, sizeof(buf) - 1, f);
                fclose(f);
                DeleteFileA(kDevMamboCmdFlag);
                raw.assign(buf, n);
            }
            else return;
        }
        while (!raw.empty() && (raw.back() == '\r' || raw.back() == '\n' || raw.back() == ' ')) raw.pop_back();
        if (raw == "stop")
        {
            StopMamboAudio();
            LogFile("Mambo audio stopped");
        }
        else if (raw.rfind("play|", 0) == 0)
        {
            const char* pathUtf8 = raw.c_str() + 5;
            int wlen = MultiByteToWideChar(CP_UTF8, 0, pathUtf8, -1, nullptr, 0);
            if (wlen > 1)
            {
                std::wstring wpath(static_cast<size_t>(wlen - 1), L'\0');
                MultiByteToWideChar(CP_UTF8, 0, pathUtf8, -1, wpath.data(), wlen);
                StopMamboAudio();
                std::wstring openMpeg = L"open \"" + wpath + L"\" type mpegvideo alias mambo_bgm";
                MCIERROR errOpen = mciSendStringW(openMpeg.c_str(), nullptr, 0, nullptr);
                if (errOpen != 0)
                {
                    std::wstring openAuto = L"open \"" + wpath + L"\" alias mambo_bgm";
                    errOpen = mciSendStringW(openAuto.c_str(), nullptr, 0, nullptr);
                }
                if (errOpen == 0)
                {
                    mciSendStringW(L"setaudio mambo_bgm volume to 900", nullptr, 0, nullptr);
                    MCIERROR errPlay = mciSendStringW(L"play mambo_bgm from 0", nullptr, 0, nullptr);
                    LogFmt("Mambo audio MCI play: path=%s errPlay=%lu", pathUtf8, (unsigned long)errPlay);
                    if (errPlay != 0)
                    {
                        StopMamboAudio();
                        BOOL psOk = PlaySoundW(wpath.c_str(), nullptr, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);
                        LogFmt("Mambo audio PlaySoundW fallback: ok=%d", psOk ? 1 : 0);
                    }
                }
                else
                {
                    BOOL psOk = PlaySoundW(wpath.c_str(), nullptr, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);
                    LogFmt("Mambo audio MCI open err=%lu -> PlaySoundW fallback ok=%d", (unsigned long)errOpen, psOk ? 1 : 0);
                }
            }
        }
    }

    void LogFile(const char* msg)
    {
        InitRuntimePaths();
        SYSTEMTIME st{};
        GetLocalTime(&st);
        if (!g_logPathW.empty())
        {
            FILE* f = _wfopen(g_logPathW.c_str(), L"a");
            if (f)
            {
                fprintf(f, "%02u:%02u:%02u.%03u [cpp] %s\n", st.wHour, st.wMinute, st.wSecond, st.wMilliseconds, msg);
                fclose(f);
            }
        }
        if (g_hasDevDir)
        {
            FILE* f = nullptr;
            fopen_s(&f, kDevLogPath, "a");
            if (f)
            {
                fprintf(f, "%02u:%02u:%02u.%03u [cpp] %s\n", st.wHour, st.wMinute, st.wSecond, st.wMilliseconds, msg);
                fclose(f);
            }
        }
    }

    void LogFmt(const char* fmt, ...)
    {
        char buf[512];
        va_list ap;
        va_start(ap, fmt);
        vsnprintf(buf, sizeof(buf), fmt, ap);
        va_end(ap);
        LogFile(buf);
    }

    void WriteEnteredFlag(const char* content)
    {
        InitRuntimePaths();
        if (!g_enteredFlagW.empty())
        {
            FILE* f = _wfopen(g_enteredFlagW.c_str(), L"w");
            if (f) { fputs(content, f); fclose(f); }
        }
        if (g_hasDevDir)
        {
            FILE* f = nullptr;
            fopen_s(&f, kDevEnteredFlag, "w");
            if (f) { fputs(content, f); fclose(f); }
        }
    }

    bool ConsumeFlagFile(const char* path)
    {
        FILE* f = nullptr;
        fopen_s(&f, path, "r");
        if (!f) return false;
        fclose(f);
        remove(path);
        return true;
    }

    // Safely invoke a UFunction bypassing UE4SS's ProcessEvent detour to prevent recursion
    void CallNoDetour(UObject* obj, UFunction* fn, void* parms)
    {
        if (!obj || !fn) return;
        Hook::InvokeProcessEventWithoutDetour(obj, fn, parms);
    }

    UObject* ReadObjectProp(UObject* obj, const wchar_t* propName)
    {
        if (!obj) return nullptr;
        void* ptr = obj->GetValuePtrByPropertyNameInChain(propName);
        if (!ptr) return nullptr;
        return *reinterpret_cast<UObject**>(ptr);
    }

    bool CallBoolGetter(UObject* obj, const wchar_t* fnName)
    {
        if (!obj) return false;
        UFunction* fn = obj->GetFunctionByNameInChain(fnName);
        if (!fn) return false;
        uint16_t sz = fn->GetParmsSize();
        if (sz == 0) return false;
        std::vector<uint8_t> buf(sz, 0);
        CallNoDetour(obj, fn, buf.data());
        FProperty* retProp = fn->GetPropertyByNameInChain(STR("ReturnValue"));
        if (retProp)
        {
            int32_t off = retProp->GetOffset_Internal();
            if (off >= 0 && off < sz) return buf[off] != 0;
        }
        return buf[0] != 0;
    }

    int32_t CallIntGetter(UObject* obj, const wchar_t* fnName)
    {
        if (!obj) return 0;
        UFunction* fn = obj->GetFunctionByNameInChain(fnName);
        if (!fn) return 0;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 4) return 0;
        std::vector<uint8_t> buf(sz, 0);
        CallNoDetour(obj, fn, buf.data());
        FProperty* retProp = fn->GetPropertyByNameInChain(STR("ReturnValue"));
        if (retProp)
        {
            int32_t off = retProp->GetOffset_Internal();
            if (off >= 0 && off + 4 <= sz)
            {
                int32_t v = 0;
                std::memcpy(&v, buf.data() + off, sizeof(v));
                return v;
            }
        }
        int32_t v = 0;
        std::memcpy(&v, buf.data(), sizeof(v));
        return v;
    }

    UObject* CallGetChildAt(UObject* panel, int32_t index)
    {
        if (!panel) return nullptr;
        UFunction* fn = panel->GetFunctionByNameInChain(STR("GetChildAt"));
        if (!fn) return nullptr;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 16) return nullptr;
        std::vector<uint8_t> buf(sz, 0);
        if (FProperty* pIdx = fn->GetPropertyByNameInChain(STR("Index")))
        {
            int32_t off = pIdx->GetOffset_Internal();
            if (off >= 0 && off + 4 <= sz) std::memcpy(buf.data() + off, &index, sizeof(index));
        }
        else
        {
            std::memcpy(buf.data(), &index, sizeof(index));
        }
        CallNoDetour(panel, fn, buf.data());
        UObject* ret = nullptr;
        if (FProperty* pRet = fn->GetPropertyByNameInChain(STR("ReturnValue")))
        {
            int32_t off = pRet->GetOffset_Internal();
            if (off >= 0 && off + 8 <= sz) std::memcpy(&ret, buf.data() + off, sizeof(ret));
        }
        return ret;
    }

    UObject* CallGetParent(UObject* widget)
    {
        if (!widget) return nullptr;
        UFunction* fn = widget->GetFunctionByNameInChain(STR("GetParent"));
        if (!fn) return nullptr;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 8) return nullptr;
        std::vector<uint8_t> buf(sz, 0);
        CallNoDetour(widget, fn, buf.data());
        UObject* ret = nullptr;
        if (FProperty* pRet = fn->GetPropertyByNameInChain(STR("ReturnValue")))
        {
            int32_t off = pRet->GetOffset_Internal();
            if (off >= 0 && off + 8 <= sz) std::memcpy(&ret, buf.data() + off, sizeof(ret));
        }
        else
        {
            std::memcpy(&ret, buf.data(), sizeof(ret));
        }
        return ret;
    }

    UObject* FindWidgetByNameRecursive(UObject* node, const wchar_t* targetName, int depth)
    {
        if (!node || depth > 8) return nullptr;
        if (node->GetName() == targetName) return node;
        int32_t cnt = CallIntGetter(node, STR("GetChildrenCount"));
        for (int32_t i = 0; i < cnt; ++i)
        {
            UObject* ch = CallGetChildAt(node, i);
            if (UObject* found = FindWidgetByNameRecursive(ch, targetName, depth + 1))
                return found;
        }
        return nullptr;
    }

    void CallSetText(UObject* target, const FText& ft)
    {
        if (!target) return;
        UFunction* fn = target->GetFunctionByNameInChain(STR("SetText"));
        if (!fn) return;
        uint16_t sz = fn->GetParmsSize();
        if (sz < FText::StaticSize()) return;
        std::vector<uint8_t> buf(sz, 0);
        int32_t off = 0;
        if (FProperty* pText = fn->GetPropertyByNameInChain(STR("InText")))
            off = pText->GetOffset_Internal();
        else if (FProperty* pText2 = fn->GetPropertyByNameInChain(STR("Text")))
            off = pText2->GetOffset_Internal();
        if (off >= 0 && off + FText::StaticSize() <= sz)
        {
            ft.CopyBorrowedTo(buf.data() + off);
            CallNoDetour(target, fn, buf.data());
        }
    }

    void CallSetVisibility(UObject* widget, uint8_t vis)
    {
        if (!widget) return;
        UFunction* fn = widget->GetFunctionByNameInChain(STR("SetVisibility"));
        if (!fn) return;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 1) return;
        std::vector<uint8_t> buf(sz, 0);
        buf[0] = vis;
        CallNoDetour(widget, fn, buf.data());
    }

    UObject* CallAddChildToVerticalBox(UObject* vb, UObject* child)
    {
        if (!vb || !child) return nullptr;
        UFunction* fn = vb->GetFunctionByNameInChain(STR("AddChildToVerticalBox"));
        if (!fn) return nullptr;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 8) return nullptr;
        std::vector<uint8_t> buf(sz, 0);
        int32_t off = 0;
        if (FProperty* pContent = fn->GetPropertyByNameInChain(STR("Content")))
            off = pContent->GetOffset_Internal();
        if (off >= 0 && off + 8 <= sz)
        {
            std::memcpy(buf.data() + off, &child, sizeof(child));
            CallNoDetour(vb, fn, buf.data());
        }
        UObject* ret = nullptr;
        if (FProperty* pRet = fn->GetPropertyByNameInChain(STR("ReturnValue")))
        {
            int32_t roff = pRet->GetOffset_Internal();
            if (roff >= 0 && roff + 8 <= sz) std::memcpy(&ret, buf.data() + roff, sizeof(ret));
        }
        return ret;
    }

    bool CopyPropBetweenObjects(UObject* dst, UObject* src, const wchar_t* propName)
    {
        if (!dst || !src) return false;
        FProperty* pSrc = src->GetPropertyByNameInChain(propName);
        FProperty* pDst = dst->GetPropertyByNameInChain(propName);
        if (!pSrc || !pDst || pSrc->GetSize() != pDst->GetSize()) return false;
        void* srcPtr = src->GetValuePtrByPropertyNameInChain(propName);
        void* dstPtr = dst->GetValuePtrByPropertyNameInChain(propName);
        if (!srcPtr || !dstPtr) return false;
        pDst->CopyCompleteValue(dstPtr, srcPtr);
        return true;
    }

    bool CallSetterWithCopiedProp(UObject* dstObj, const wchar_t* fnName, const wchar_t* paramName,
                                  UObject* srcObj, const wchar_t* srcPropName)
    {
        if (!dstObj || !srcObj) return false;
        UFunction* fn = dstObj->GetFunctionByNameInChain(fnName);
        if (!fn) return false;
        FProperty* pParam = fn->GetPropertyByNameInChain(paramName);
        FProperty* pSrc   = srcObj->GetPropertyByNameInChain(srcPropName);
        void* srcPtr      = srcObj->GetValuePtrByPropertyNameInChain(srcPropName);
        if (!pParam || !pSrc || !srcPtr || pParam->GetSize() != pSrc->GetSize()) return false;

        uint16_t sz = fn->GetParmsSize();
        int32_t off = pParam->GetOffset_Internal();
        if (off < 0 || off + pParam->GetSize() > sz) return false;

        std::vector<uint8_t> buf(sz, 0);
        pParam->InitializeValue(buf.data() + off);
        pParam->CopyCompleteValue(buf.data() + off, srcPtr);
        CallNoDetour(dstObj, fn, buf.data());
        pParam->DestroyValue(buf.data() + off);
        return true;
    }

    void CallSetFloatParam(UObject* target, const wchar_t* fnName, float val)
    {
        if (!target) return;
        UFunction* fn = target->GetFunctionByNameInChain(fnName);
        if (!fn) return;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 4) return;
        std::vector<uint8_t> buf(sz, 0);
        std::memcpy(buf.data(), &val, sizeof(val));
        CallNoDetour(target, fn, buf.data());
    }

    float CallFloatGetter(UObject* target, const wchar_t* fnName, float fallback = 1.0f)
    {
        if (!target) return fallback;
        UFunction* fn = target->GetFunctionByNameInChain(fnName);
        if (!fn) return fallback;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 4) return fallback;
        std::vector<uint8_t> buf(sz, 0);
        CallNoDetour(target, fn, buf.data());
        float v = fallback;
        if (FProperty* pRet = fn->GetPropertyByNameInChain(STR("ReturnValue")))
        {
            int32_t off = pRet->GetOffset_Internal();
            if (off >= 0 && off + 4 <= sz) std::memcpy(&v, buf.data() + off, sizeof(v));
        }
        else
        {
            std::memcpy(&v, buf.data(), sizeof(v));
        }
        return v;
    }

    uint8_t CallByteGetter(UObject* target, const wchar_t* fnName, uint8_t fallback = 0)
    {
        if (!target) return fallback;
        UFunction* fn = target->GetFunctionByNameInChain(fnName);
        if (!fn) return fallback;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 1) return fallback;
        std::vector<uint8_t> buf(sz, 0);
        CallNoDetour(target, fn, buf.data());
        if (FProperty* pRet = fn->GetPropertyByNameInChain(STR("ReturnValue")))
        {
            int32_t off = pRet->GetOffset_Internal();
            if (off >= 0 && off < sz) return buf[off];
        }
        return buf[0];
    }

    void ApplyNativeTitleButtonStyle(UObject* dstBtn, UObject* refBtn, UObject* dstSlot)
    {
        if (!dstBtn || !refBtn) return;

        // 1. 复刻 WB_UINavButton_UseImage_C 尺寸与样式参数（与原版按钮 100% 一致）
        CopyPropBetweenObjects(dstBtn, refBtn, STR("In Width Override"));
        CopyPropBetweenObjects(dstBtn, refBtn, STR("In Height Override"));
        CopyPropBetweenObjects(dstBtn, refBtn, STR("FontSize"));
        CopyPropBetweenObjects(dstBtn, refBtn, STR("Button Style"));

        if (UObject* dstSB = ReadObjectProp(dstBtn, STR("SizeBox_0")))
        {
            if (UObject* refSB = ReadObjectProp(refBtn, STR("SizeBox_0")))
            {
                if (void* pW = refSB->GetValuePtrByPropertyNameInChain(STR("WidthOverride")))
                    CallSetFloatParam(dstSB, STR("SetWidthOverride"), *reinterpret_cast<float*>(pW));
                if (void* pH = refSB->GetValuePtrByPropertyNameInChain(STR("HeightOverride")))
                    CallSetFloatParam(dstSB, STR("SetHeightOverride"), *reinterpret_cast<float*>(pH));
            }
        }

        // 2. 复刻 NavButton 完整黑底红字/悬停高亮贴图样式（Normal/Hovered/Pressed）
        if (UObject* dstNB = ReadObjectProp(dstBtn, STR("NavButton")))
        {
            if (UObject* refNB = ReadObjectProp(refBtn, STR("NavButton")))
            {
                CallSetterWithCopiedProp(dstNB, STR("SetStyle"), STR("InStyle"), refNB, STR("WidgetStyle"));
            }
        }

        // 3. 复刻 NavText 鲜红配色 (1.0, 0.0, 0.102, 1.0) 与字体大小/阴影
        if (UObject* dstNT = ReadObjectProp(dstBtn, STR("NavText")))
        {
            if (UObject* refNT = ReadObjectProp(refBtn, STR("NavText")))
            {
                CallSetterWithCopiedProp(dstNT, STR("SetColorAndOpacity"), STR("InColorAndOpacity"), refNT, STR("ColorAndOpacity"));
                CallSetterWithCopiedProp(dstNT, STR("SetFont"), STR("InFontInfo"), refNT, STR("Font"));
                CallSetterWithCopiedProp(dstNT, STR("SetShadowOffset"), STR("InShadowOffset"), refNT, STR("ShadowOffset"));
                CallSetterWithCopiedProp(dstNT, STR("SetShadowColorAndOpacity"), STR("InShadowColorAndOpacity"), refNT, STR("ShadowColorAndOpacity"));
            }
        }

        // 4. 复刻 VerticalBoxSlot 间距 (0, 8, 0, 2) 与对齐方式
        if (UObject* refSlot = ReadObjectProp(refBtn, STR("Slot")))
        {
            UObject* targetSlot = dstSlot ? dstSlot : ReadObjectProp(dstBtn, STR("Slot"));
            if (targetSlot)
            {
                CallSetterWithCopiedProp(targetSlot, STR("SetPadding"), STR("InPadding"), refSlot, STR("Padding"));
                CallSetterWithCopiedProp(targetSlot, STR("SetHorizontalAlignment"), STR("InHorizontalAlignment"), refSlot, STR("HorizontalAlignment"));
                CallSetterWithCopiedProp(targetSlot, STR("SetVerticalAlignment"), STR("InVerticalAlignment"), refSlot, STR("VerticalAlignment"));
            }
        }
    }

    UObject* CallCreateWidget(UObject* pc, UObject* widgetClass)
    {
        if (!pc || !widgetClass) return nullptr;
        UObject* lib = UObjectGlobals::StaticFindObject<UObject*>(
            nullptr, nullptr, STR("/Script/UMG.Default__WidgetBlueprintLibrary"));
        if (!lib) return nullptr;
        UFunction* fn = lib->GetFunctionByNameInChain(STR("Create"));
        if (!fn) return nullptr;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 32) return nullptr;
        std::vector<uint8_t> buf(sz, 0);
        auto setPtr = [&](const wchar_t* name, UObject* val) {
            if (FProperty* p = fn->GetPropertyByNameInChain(name))
            {
                int32_t off = p->GetOffset_Internal();
                if (off >= 0 && off + 8 <= sz) std::memcpy(buf.data() + off, &val, sizeof(val));
            }
        };
        setPtr(STR("WorldContextObject"), pc);
        setPtr(STR("WidgetType"), widgetClass);
        setPtr(STR("OwningPlayer"), pc);
        CallNoDetour(lib, fn, buf.data());
        UObject* ret = nullptr;
        if (FProperty* pRet = fn->GetPropertyByNameInChain(STR("ReturnValue")))
        {
            int32_t off = pRet->GetOffset_Internal();
            if (off >= 0 && off + 8 <= sz) std::memcpy(&ret, buf.data() + off, sizeof(ret));
        }
        return ret;
    }

    void CallAddToViewport(UObject* widget, int32_t zOrder)
    {
        if (!widget) return;
        UFunction* fn = widget->GetFunctionByNameInChain(STR("AddToViewport"));
        if (!fn) return;
        uint16_t sz = fn->GetParmsSize();
        if (sz < 4) return;
        std::vector<uint8_t> buf(sz, 0);
        std::memcpy(buf.data(), &zOrder, sizeof(zOrder));
        CallNoDetour(widget, fn, buf.data());
    }

    void CallSetPosAndSize(UObject* widget, double x, double y, double w, double h)
    {
        if (!widget) return;
        struct FVec2D { double X; double Y; };
        if (UFunction* fnPos = widget->GetFunctionByNameInChain(STR("SetPositionInViewport")))
        {
            uint16_t sz = fnPos->GetParmsSize();
            std::vector<uint8_t> buf(sz, 0);
            FVec2D pos{ x, y };
            if (FProperty* p = fnPos->GetPropertyByNameInChain(STR("Position")))
            {
                int32_t off = p->GetOffset_Internal();
                if (off >= 0 && off + static_cast<int32_t>(sizeof(pos)) <= sz) std::memcpy(buf.data() + off, &pos, sizeof(pos));
            }
            else if (sz >= sizeof(pos)) std::memcpy(buf.data(), &pos, sizeof(pos));
            CallNoDetour(widget, fnPos, buf.data());
        }
        if (UFunction* fnSz = widget->GetFunctionByNameInChain(STR("SetDesiredSizeInViewport")))
        {
            uint16_t sz = fnSz->GetParmsSize();
            std::vector<uint8_t> buf(sz, 0);
            FVec2D size{ w, h };
            if (FProperty* p = fnSz->GetPropertyByNameInChain(STR("Size")))
            {
                int32_t off = p->GetOffset_Internal();
                if (off >= 0 && off + static_cast<int32_t>(sizeof(size)) <= sz) std::memcpy(buf.data() + off, &size, sizeof(size));
            }
            else if (sz >= sizeof(size)) std::memcpy(buf.data(), &size, sizeof(size));
            CallNoDetour(widget, fnSz, buf.data());
        }
    }

    void CallSetLinearColorParam(UObject* target, const wchar_t* fnName, float r, float g, float b, float a)
    {
        if (!target) return;
        UFunction* fn = target->GetFunctionByNameInChain(fnName);
        if (!fn) return;
        struct FLinCol { float R, G, B, A; };
        uint16_t sz = fn->GetParmsSize();
        if (sz < sizeof(FLinCol)) return;
        std::vector<uint8_t> buf(sz, 0);
        FLinCol col{ r, g, b, a };
        std::memcpy(buf.data(), &col, sizeof(col));
        CallNoDetour(target, fn, buf.data());
    }

    void CallCameraFadeBlack(UObject* pc)
    {
        if (!pc) return;
        UObject* gs = UObjectGlobals::StaticFindObject<UObject*>(
            nullptr, nullptr, STR("/Script/Engine.Default__GameplayStatics"));
        if (!gs) return;
        UFunction* fnGetCam = gs->GetFunctionByNameInChain(STR("GetPlayerCameraManager"));
        if (!fnGetCam) return;
        uint16_t sz = fnGetCam->GetParmsSize();
        std::vector<uint8_t> buf(sz, 0);
        if (FProperty* pCtx = fnGetCam->GetPropertyByNameInChain(STR("WorldContextObject")))
        {
            int32_t off = pCtx->GetOffset_Internal();
            if (off >= 0 && off + 8 <= sz) std::memcpy(buf.data() + off, &pc, sizeof(pc));
        }
        CallNoDetour(gs, fnGetCam, buf.data());
        UObject* pcm = nullptr;
        if (FProperty* pRet = fnGetCam->GetPropertyByNameInChain(STR("ReturnValue")))
        {
            int32_t off = pRet->GetOffset_Internal();
            if (off >= 0 && off + 8 <= sz) std::memcpy(&pcm, buf.data() + off, sizeof(pcm));
        }
        if (!pcm) return;
        UFunction* fnFade = pcm->GetFunctionByNameInChain(STR("StartCameraFade"));
        if (!fnFade) return;
        uint16_t fsz = fnFade->GetParmsSize();
        std::vector<uint8_t> fbuf(fsz, 0);
        auto setF = [&](const wchar_t* n, float v) {
            if (FProperty* p = fnFade->GetPropertyByNameInChain(n)) {
                int32_t off = p->GetOffset_Internal();
                if (off >= 0 && off + 4 <= fsz) std::memcpy(fbuf.data() + off, &v, 4);
            }
        };
        auto setB = [&](const wchar_t* n, uint8_t v) {
            if (FProperty* p = fnFade->GetPropertyByNameInChain(n)) {
                int32_t off = p->GetOffset_Internal();
                if (off >= 0 && off < fsz) fbuf[off] = v;
            }
        };
        setF(STR("FromAlpha"), 1.0f);
        setF(STR("ToAlpha"), 1.0f);
        setF(STR("Duration"), 0.01f);
        // Color FLinearColor (0,0,0,1)
        if (FProperty* pCol = fnFade->GetPropertyByNameInChain(STR("Color")))
        {
            int32_t off = pCol->GetOffset_Internal();
            float c[4] = { 0.0f, 0.0f, 0.0f, 1.0f };
            if (off >= 0 && off + 16 <= fsz) std::memcpy(fbuf.data() + off, c, 16);
        }
        setB(STR("bShouldFadeAudio"), 0);
        setB(STR("bHoldWhenFinished"), 1);
        CallNoDetour(pcm, fnFade, fbuf.data());
    }

    void CallSetRenderScale(UObject* widget, double sx, double sy)
    {
        if (!widget) return;
        UFunction* fn = widget->GetFunctionByNameInChain(STR("SetRenderScale"));
        if (!fn) return;
        struct FVec2D { double X; double Y; };
        uint16_t sz = fn->GetParmsSize();
        if (sz < sizeof(FVec2D)) return;
        std::vector<uint8_t> buf(sz, 0);
        FVec2D sc{ sx, sy };
        std::memcpy(buf.data(), &sc, sizeof(sc));
        CallNoDetour(widget, fn, buf.data());
    }

    void ShowLoadingSplash67(UObject* pc)
    {
        if (!pc) return;
        // 1. 引擎级硬件纯黑 + UMG 100% 全屏纯黑双保险（SetRenderScale 10×25 彻底盖死标题页！）
        CallCameraFadeBlack(pc);
        UObject* beltCls = UObjectGlobals::StaticFindObject<UObject*>(
            nullptr, nullptr, STR("/Game/Bacchus/Art/UI/Common/WB_MessageBlackBelt.WB_MessageBlackBelt_C"));
        if (beltCls)
        {
            if (UObject* bg = CallCreateWidget(pc, beltCls))
            {
                CallAddToViewport(bg, 9990);
                CallSetVisibility(bg, 0);
                CallSetPosAndSize(bg, 0.0, 0.0, 1920.0, 1200.0);
                if (UObject* wt = ReadObjectProp(bg, STR("WidgetTree")))
                {
                    if (UObject* root = ReadObjectProp(wt, STR("RootWidget")))
                    {
                        if (UObject* img = FindWidgetByNameRecursive(root, STR("Image_23"), 0))
                        {
                            CallSetLinearColorParam(img, STR("SetColorAndOpacity"), 0.0f, 0.0f, 0.0f, 1.0f);
                            CallSetRenderScale(img, 10.0, 25.0);
                        }
                        if (UObject* tb = FindWidgetByNameRecursive(root, STR("TextBlock_38"), 0))
                        {
                            CallSetVisibility(tb, 1);
                        }
                    }
                }
            }
        }
        // 2. 屏幕正中居中显示一行字：「欢迎来到67酒馆」（无按钮底框，暖白清晰字体！）
        UObject* btnCls = UObjectGlobals::StaticFindObject<UObject*>(
            nullptr, nullptr, STR("/Game/Bacchus/Art/UI/UINav/WB_UINavButton_Text.WB_UINavButton_Text_C"));
        if (btnCls)
        {
            if (UObject* lbl = CallCreateWidget(pc, btnCls))
            {
                CallAddToViewport(lbl, 9999);
                CallSetVisibility(lbl, 0);
                CallSetPosAndSize(lbl, 560.0, 560.0, 800.0, 80.0);
                FText ft = UKismetTextLibrary::Conv_StringToText(FString(STR("欢迎来到67酒馆")));
                CallSetText(lbl, ft);
                if (UObject* navBtn = ReadObjectProp(lbl, STR("NavButton")))
                {
                    CallSetLinearColorParam(navBtn, STR("SetBackgroundColor"), 0.0f, 0.0f, 0.0f, 0.0f);
                }
                if (UObject* navText = ReadObjectProp(lbl, STR("NavText")))
                {
                    CallSetText(navText, ft);
                    if (UFunction* fnCol = navText->GetFunctionByNameInChain(STR("SetColorAndOpacity")))
                    {
                        uint16_t sz = fnCol->GetParmsSize();
                        if (sz >= 16)
                        {
                            std::vector<uint8_t> buf(sz, 0);
                            float col[4] = { 1.0f, 0.96f, 0.90f, 1.0f };
                            std::memcpy(buf.data(), col, sizeof(col));
                            CallNoDetour(navText, fnCol, buf.data());
                        }
                    }
                }
            }
        }
        LogFile("ShowLoadingSplash67 (full-screen CameraFade black + centered text) displayed!");
    }

    void CallOpenSandboxLevel(UObject* pc)
    {
        if (!pc) return;
        UObject* gs = UObjectGlobals::StaticFindObject<UObject*>(
            nullptr, nullptr, STR("/Script/Engine.Default__GameplayStatics"));
        if (!gs) { LogFile("OpenLevel failed: no Default__GameplayStatics"); return; }
        UFunction* fn = gs->GetFunctionByNameInChain(STR("OpenLevel"));
        if (!fn) { LogFile("OpenLevel failed: no OpenLevel UFunction"); return; }

        uint16_t sz = fn->GetParmsSize();
        std::vector<uint8_t> buf(sz, 0);

        if (FProperty* pCtx = fn->GetPropertyByNameInChain(STR("WorldContextObject")))
        {
            int32_t off = pCtx->GetOffset_Internal();
            if (off >= 0 && off + 8 <= sz) std::memcpy(buf.data() + off, &pc, sizeof(pc));
        }
        if (FProperty* pLvl = fn->GetPropertyByNameInChain(STR("LevelName")))
        {
            int32_t off = pLvl->GetOffset_Internal();
            FName lvlName(STR("/Game/Bacchus/Maps/Sandbox/MainGame/LV_Sandbox_MainGame"), FNAME_Add);
            if (off >= 0 && off + static_cast<int32_t>(sizeof(FName)) <= sz)
                std::memcpy(buf.data() + off, &lvlName, sizeof(FName));
        }
        if (FProperty* pAbs = fn->GetPropertyByNameInChain(STR("bAbsolute")))
        {
            int32_t off = pAbs->GetOffset_Internal();
            if (off >= 0 && off < sz) buf[off] = 1;
        }
        // Options FString stays zero-initialized (empty FString)
        LogFile("Calling GameplayStatics::OpenLevel(LV_Sandbox_MainGame) natively from C++!");
        CallNoDetour(gs, fn, buf.data());
    }
}

class PukeyPvPMod : public CppUserModBase
{
public:
    PukeyPvPMod() : CppUserModBase()
    {
        ModName = STR("PukeyPvPMod");
        ModVersion = STR("2.0");
        ModDescription = STR("Native C++ WB_Title_C::Construct hook + Steam P2P Bridge for PUKEY Multiplayer");
        ModAuthors = STR("67Tavern");
        InitRuntimePaths();
        LogFile("=== PukeyPvPMod v2.0 loaded (Native Title Hook + Steam Lobby/P2P) ===");
        PukeySteam::Bridge::Instance().Init(g_runtimeDir, &LogFile);
    }

    ~PukeyPvPMod() override = default;

    auto on_unreal_init() -> void override
    {
        LogFile("on_unreal_init: registering native ProcessEvent & EngineTick post-hooks");

        Hook::FCallbackOptions peOpts{};
        peOpts.OwnerModName = STR("PukeyPvPMod");
        peOpts.HookName = STR("WB_Title_Construct_PostHook");

        Hook::RegisterProcessEventPostCallback(
            [this](Hook::TCallbackIterationData<void>&, UObject* Context, UFunction* Function, void* Parms)
            {
                OnProcessEventPost(Context, Function, Parms);
            },
            peOpts);

        Hook::FCallbackOptions tickOpts{};
        tickOpts.OwnerModName = STR("PukeyPvPMod");
        tickOpts.HookName = STR("TitleButtonClickPoll");

        Hook::RegisterEngineTickPostCallback(
            [this](Hook::TCallbackIterationData<void>&, UEngine*, float, bool)
            {
                OnEngineTickPost();
            },
            tickOpts);

        LogFile("Hooks registered successfully!");
    }

private:
    void EnsureNamesCached()
    {
        if (m_namesCached) return;
        m_fnConstruct   = FName(STR("Construct"), FNAME_Add);
        m_fnDestruct    = FName(STR("Destruct"), FNAME_Add);
        m_fnClickButton = FName(STR("ClickButton"), FNAME_Add);
        m_clsTitle      = FName(STR("WB_Title_C"), FNAME_Add);
        m_clsNavBtn     = FName(STR("WB_UINavButton_UseImage_C"), FNAME_Add);
        m_nameVBox      = FName(STR("VerticalBox_0"), FNAME_Add);
        m_namesCached   = true;
    }

    void ClearTitleRefs(const char* reason)
    {
        if (m_title || m_pvpBtn)
        {
            LogFmt("Clearing title refs (%s)", reason);
        }
        m_title = nullptr;
        m_pvpBtn = nullptr;
        m_pvpNavBtn = nullptr;
        m_refBtn = nullptr;
        m_animRing.clear();
        m_animRingIdx = 0;
        m_pvpOpacity = 0.0f;
    }

    struct AnimFrameSample
    {
        std::vector<uint8_t> transformBytes;
        float opacity = 1.0f;
        uint8_t vis = 0;
    };

    bool CaptureWidgetAnimSample(UObject* w, AnimFrameSample& out)
    {
        if (!w) return false;
        FProperty* pTr = w->GetPropertyByNameInChain(STR("RenderTransform"));
        void* trPtr = w->GetValuePtrByPropertyNameInChain(STR("RenderTransform"));
        if (!pTr || !trPtr || pTr->GetSize() <= 0) return false;
        out.transformBytes.resize(static_cast<size_t>(pTr->GetSize()));
        std::memcpy(out.transformBytes.data(), trPtr, out.transformBytes.size());
        out.opacity = CallFloatGetter(w, STR("GetRenderOpacity"), 1.0f);
        out.vis     = CallByteGetter(w, STR("GetVisibility"), 0);
        return true;
    }

    void ApplyWidgetAnimSample(UObject* w, const AnimFrameSample& s)
    {
        if (!w) return;
        if (UFunction* fnTr = w->GetFunctionByNameInChain(STR("SetRenderTransform")))
        {
            if (FProperty* pIn = fnTr->GetPropertyByNameInChain(STR("InTransform")))
            {
                uint16_t sz = fnTr->GetParmsSize();
                int32_t off = pIn->GetOffset_Internal();
                if (off >= 0 && static_cast<size_t>(pIn->GetSize()) == s.transformBytes.size() && off + pIn->GetSize() <= sz)
                {
                    std::vector<uint8_t> buf(sz, 0);
                    std::memcpy(buf.data() + off, s.transformBytes.data(), s.transformBytes.size());
                    CallNoDetour(w, fnTr, buf.data());
                }
            }
        }
        CallSetFloatParam(w, STR("SetRenderOpacity"), s.opacity);
        CallSetVisibility(w, s.vis);
        m_pvpOpacity = s.opacity;
    }

    void SyncTitleButtonAnimFromRef(bool primeRing)
    {
        if (!m_pvpBtn || !m_refBtn) return;
        AnimFrameSample cur{};
        if (!CaptureWidgetAnimSample(m_refBtn, cur)) return;
        constexpr size_t kCascadeFrames = 4; // 约 60ms 优雅级联延迟，紧跟「退出」从下方滑入！
        if (primeRing || m_animRing.size() != kCascadeFrames)
        {
            m_animRing.assign(kCascadeFrames, cur);
            m_animRingIdx = 0;
            ApplyWidgetAnimSample(m_pvpBtn, cur);
            return;
        }
        // 读取 4 帧前的历史位姿应用到「联机模式」，并写入当前帧位姿
        const AnimFrameSample delayed = m_animRing[m_animRingIdx];
        m_animRing[m_animRingIdx] = cur;
        m_animRingIdx = (m_animRingIdx + 1) % kCascadeFrames;
        ApplyWidgetAnimSample(m_pvpBtn, delayed);
    }

    UObject* FindTitleVerticalBox(UObject* titleWidget)
    {
        // Fast path 1: direct property VerticalBox_0
        if (UObject* vb = ReadObjectProp(titleWidget, STR("VerticalBox_0")))
            return vb;
        // Fast path 2: walk up parents of Button_NewGame to find VerticalBox_0 (or any VerticalBox)
        if (UObject* cur = ReadObjectProp(titleWidget, STR("Button_NewGame")))
        {
            for (int step = 0; step < 5 && cur; ++step)
            {
                cur = CallGetParent(cur);
                if (!cur) break;
                if (cur->GetName() == STR("VerticalBox_0") ||
                    (cur->GetClassPrivate() && cur->GetClassPrivate()->GetName() == STR("VerticalBox")))
                {
                    return cur;
                }
            }
        }
        // Fallback: walk WidgetTree->RootWidget comparing formatted GetName() ("VerticalBox_0")
        if (UObject* wt = ReadObjectProp(titleWidget, STR("WidgetTree")))
        {
            if (UObject* root = ReadObjectProp(wt, STR("RootWidget")))
                return FindWidgetByNameRecursive(root, STR("VerticalBox_0"), 0);
        }
        return nullptr;
    }

    void InstallPvpButtonOnTitle(UObject* titleWidget)
    {
        if (!titleWidget) return;
        if (titleWidget == m_title && m_pvpBtn) return;

        UObject* vb = FindTitleVerticalBox(titleWidget);
        if (!vb)
        {
            LogFile("Construct(WB_Title_C): VerticalBox_0 not found!");
            return;
        }

        // 选取原版标题按钮作为 1:1 视觉与入场动画模板（优先 Button_Exit，兜底 Button_NewGame）
        UObject* refBtn = ReadObjectProp(titleWidget, STR("Button_Exit"));
        if (!refBtn) refBtn = ReadObjectProp(titleWidget, STR("Button_NewGame"));

        // 防止重复挂载：识别此前动态创建的 WB_UINavButton_UseImage_C_*（绝不误匹配原生 Button_* 命名子项！）
        int32_t cnt = CallIntGetter(vb, STR("GetChildrenCount"));
        UObject* existing = nullptr;
        for (int32_t i = 0; i < cnt; ++i)
        {
            UObject* ch = CallGetChildAt(vb, i);
            if (!ch) continue;
            auto chName = ch->GetName();
            if (chName.rfind(STR("WB_UINavButton_UseImage_C_"), 0) == 0 ||
                chName.rfind(STR("WB_UINavButton_Text_C_"), 0) == 0)
            {
                existing = ch;
                break;
            }
        }

        FText labelText = UKismetTextLibrary::Conv_StringToText(FString(STR("联机模式")));

        UObject* btn = existing;
        UObject* dstSlot = nullptr;
        if (!btn)
        {
            UObject* pc = UObjectGlobals::FindFirstOf(STR("PlayerController"));
            UObject* btnCls = refBtn ? static_cast<UObject*>(refBtn->GetClassPrivate()) : nullptr;
            if (!btnCls)
            {
                btnCls = UObjectGlobals::StaticFindObject<UObject*>(
                    nullptr, nullptr, STR("/Game/Bacchus/Art/UI/UINav/WB_UINavButton_UseImage.WB_UINavButton_UseImage_C"));
            }
            if (!pc || !btnCls)
            {
                LogFmt("Construct(WB_Title_C): missing deps pc=%p btnCls=%p", pc, btnCls);
                return;
            }
            btn = CallCreateWidget(pc, btnCls);
            if (!btn)
            {
                LogFile("Construct(WB_Title_C): CreateWidget failed!");
                return;
            }
            CallSetVisibility(btn, 0); // Visible
            dstSlot = CallAddChildToVerticalBox(vb, btn);
            LogFmt("Construct(WB_Title_C): mounted native UseImage button %p into VerticalBox_0 (prevChildren=%d)", btn, cnt);
        }
        else
        {
            LogFmt("Construct(WB_Title_C): reusing existing button %p", btn);
        }

        // 1:1 复刻原版按钮的黑底贴图、悬停光效、鲜红文字色、字号与 VerticalBoxSlot 间距！
        ApplyNativeTitleButtonStyle(btn, refBtn, dstSlot);

        // Set text after styling & reparenting
        CallSetText(btn, labelText);
        if (UObject* navText = ReadObjectProp(btn, STR("NavText")))
            CallSetText(navText, labelText);

        m_title     = titleWidget;
        m_pvpBtn    = btn;
        m_pvpNavBtn = ReadObjectProp(btn, STR("NavButton"));
        m_refBtn    = refBtn;
        m_inMultiplayerSession = false; // 返回标题后彻底退出联机态，绝不干涉单机游玩！
        m_armedTick = m_tickCount + 30; // ~0.5s arm delay
        m_lmbWasDown = (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
        m_f2WasDown  = (GetAsyncKeyState(VK_F2) & 0x8000) != 0;
        // 立刻同步原版按钮的初始入场位姿（入场前先隐藏在下方，零闪现！）
        SyncTitleButtonAnimFromRef(true);
        LogFmt("Title hook ready: title=%p btn=%p navBtn=%p refBtn=%p op=%.2f", m_title, m_pvpBtn, m_pvpNavBtn, m_refBtn, m_pvpOpacity);
    }

    void TryAttachExistingTitle()
    {
        std::vector<UObject*> titles;
        UObjectGlobals::FindAllOf(STR("WB_Title_C"), titles);
        for (UObject* t : titles)
        {
            if (!t) continue;
            auto nm = t->GetName();
            if (nm.rfind(STR("Default__"), 0) == 0) continue;
            if (!CallBoolGetter(t, STR("IsInViewport"))) continue;
            LogFmt("Late-init fallback found already-live WB_Title_C %p — mounting button!", t);
            InstallPvpButtonOnTitle(t);
            if (m_title && m_pvpBtn) break;
        }
        if (!m_title && !m_loggedLateDiag && m_tickCount >= 240)
        {
            m_loggedLateDiag = true;
            LogFmt("Title fallback diag (tick=%llu): WB_Title_C instances=%zu",
                   static_cast<unsigned long long>(m_tickCount), titles.size());
            for (UObject* t : titles)
            {
                if (!t) continue;
                auto nm = t->GetName();
                if (nm.rfind(STR("Default__"), 0) == 0) continue;
                bool inv = CallBoolGetter(t, STR("IsInViewport"));
                bool vis = CallBoolGetter(t, STR("IsVisible"));
                LogFmt("  cand %p inViewport=%d isVisible=%d", t, inv ? 1 : 0, vis ? 1 : 0);
            }
        }
    }

    void TriggerEnterMultiplayer(const char* source)
    {
        if (m_entering || m_pendingOpenTicks > 0) return;
        m_entering = true;
        m_inMultiplayerSession = true;
        LogFmt("=== ENTER MULTIPLAYER triggered by %s -> showing 67 tavern black splash ===", source);
        if (m_title) CallSetVisibility(m_title, 1);
        ClearTitleRefs("entering_multiplayer");
        WriteEnteredFlag(source);
        UObject* pc = UObjectGlobals::FindFirstOf(STR("PlayerController"));
        ShowLoadingSplash67(pc);
        // 延迟 ~24 帧 (~0.4s) 让纯黑「欢迎来到67酒馆」画面稳定呈现后再切关卡，无缝交接给沙盒！
        m_pendingOpenTicks = 24;
        m_attachCooldownTicks = 150;
        m_entering = false;
    }

    void OnProcessEventPost(UObject* Context, UFunction* Function, void*)
    {
        if (!Context || !Function) return;
        if (m_inHook) return;

        EnsureNamesCached();
        FName fnName = Function->GetNamePrivate();

        // Ultra-fast integer FName filter on the ProcessEvent hot path
        if (fnName == m_fnConstruct)
        {
            UClass* c = Context->GetClassPrivate();
            if (c && c->GetNamePrivate() == m_clsTitle)
            {
                m_inHook = true;
                InstallPvpButtonOnTitle(Context);
                m_inHook = false;
            }
            return;
        }

        if (fnName == m_fnDestruct)
        {
            if (Context == m_title)
            {
                ClearTitleRefs("WB_Title_C::Destruct");
            }
            return;
        }

        if (m_pvpBtn && fnName == m_fnClickButton)
        {
            if (Context == m_pvpBtn || (m_pvpNavBtn && Context == m_pvpNavBtn))
            {
                if (m_tickCount >= m_armedTick)
                {
                    m_inHook = true;
                    TriggerEnterMultiplayer("ProcessEvent::ClickButton");
                    m_inHook = false;
                }
            }
        }
    }

    void OnEngineTickPost()
    {
        ++m_tickCount;
        if (m_inHook || m_entering) return;

        // 延迟触发 OpenLevel（让「欢迎来到67酒馆」黑屏加载幕先完整渲染出来）
        if (m_pendingOpenTicks > 0)
        {
            --m_pendingOpenTicks;
            if (m_pendingOpenTicks == 0)
            {
                m_inHook = true;
                UObject* pc = UObjectGlobals::FindFirstOf(STR("PlayerController"));
                CallOpenSandboxLevel(pc);
                m_inHook = false;
            }
            return;
        }

        if ((m_tickCount % 2) == 0)
        {
            // 仅在玩家主动点击「联机模式」进入联机沙盒期间启用语音/硬件ESC，单机游玩期间 0 干涉！
            bool inMultiplayerSandbox = m_inMultiplayerSession && (m_title == nullptr) && (UObjectGlobals::FindFirstOf(STR("BP_PlayerController_MainGame_C")) != nullptr);
            PukeySteam::Bridge::Instance().Tick(inMultiplayerSandbox);
        }
        if ((m_tickCount % 8) == 0)
        {
            PollMamboAudioCmd();
        }

        if (m_attachCooldownTicks > 0) --m_attachCooldownTicks;

        if (!m_title || !m_pvpBtn)
        {
            // 若玩家电脑加载较慢 / 杀毒首次扫描导致 UE4SS on_unreal_init 晚于 WB_Title_C::Construct，
            // 首帧及每 30 帧 (~0.5s) 主动扫描已存在的标题页实例并补挂「联机模式」按钮！
            if (m_attachCooldownTicks == 0 && (m_tickCount == 1 || (m_tickCount % 30) == 0))
            {
                m_inHook = true;
                TryAttachExistingTitle();
                m_inHook = false;
            }
            return;
        }

        m_inHook = true;

        // Verify root title widget is still live in viewport
        if ((m_tickCount % 15) == 0)
        {
            if (!CallBoolGetter(m_title, STR("IsInViewport")))
            {
                ClearTitleRefs("title_not_in_viewport");
                m_inHook = false;
                return;
            }
        }

        // 逐帧同步原版按钮（Button_Exit）的从下往上平移+淡入位姿（带 4 帧级联延迟，丝滑跟随入场！）
        SyncTitleButtonAnimFromRef(false);

        // 公开版：绝不自动跳过开场动画、绝不自动进联机，仅在玩家主动点击标题页「联机模式」按钮时进入！
        bool lmbDown = (GetAsyncKeyState(VK_LBUTTON) & 0x8000) != 0;
        bool lmbEdge = lmbDown && !m_lmbWasDown;
        m_lmbWasDown = lmbDown;

        if (m_tickCount >= m_armedTick && m_pvpOpacity >= 0.45f && lmbEdge)
        {
            bool hovered = CallBoolGetter(m_pvpBtn, STR("IsHovered"))
                        || (m_pvpNavBtn && CallBoolGetter(m_pvpNavBtn, STR("IsHovered")));
            if (hovered)
            {
                TriggerEnterMultiplayer("LMB_IsHovered");
            }
        }

        m_inHook = false;
    }

    bool m_namesCached{false};
    FName m_fnConstruct{};
    FName m_fnDestruct{};
    FName m_fnClickButton{};
    FName m_clsTitle{};
    FName m_clsNavBtn{};
    FName m_nameVBox{};

    UObject* m_title{nullptr};
    UObject* m_pvpBtn{nullptr};
    UObject* m_pvpNavBtn{nullptr};
    UObject* m_refBtn{nullptr};
    std::vector<AnimFrameSample> m_animRing;
    size_t m_animRingIdx{0};
    float  m_pvpOpacity{0.0f};

    uint64_t m_tickCount{0};
    uint64_t m_armedTick{0};
    int32_t  m_pendingOpenTicks{0};
    int32_t  m_attachCooldownTicks{0};
    bool m_inHook{false};
    bool m_entering{false};
    bool m_inMultiplayerSession{false};
    bool m_lmbWasDown{false};
    bool m_f2WasDown{false};
    bool m_loggedLateDiag{false};
};

#define PUKP_MOD_API extern "C" __declspec(dllexport)

PUKP_MOD_API RC::CppUserModBase* start_mod()
{
    return new PukeyPvPMod();
}

PUKP_MOD_API void uninstall_mod(RC::CppUserModBase* mod)
{
    StopMamboAudio();
    PukeySteam::Bridge::Instance().Shutdown();
    LogFile("uninstall_mod called");
    delete mod;
}
