#!/bin/bash
# 合并后的构建脚本，支持APK和XAPK格式
# 公共变量参数 部分从Github Action中传入
BUILD_TOOLS_DIR=$(find ${ANDROID_HOME}/build-tools -maxdepth 1 -type d | sort -V | tail -n 1)
AAPT_PATH="${BUILD_TOOLS_DIR}/aapt"
DOWNLOAD_DIR="."
GAME_SERVER=$1
APK_URL=$2
# 渠道名匹配忽略大小写：huawei / HuAWei 都能认，产物名仍按原始填法
SERVER_UC=$(printf '%s' "${GAME_SERVER}" | tr 'a-z' 'A-Z')
BUILD_TYPE="APK" # 默认构建类型
DOWNLOAD_MODE="url" # 默认按直链下载，可选 xapk / huawei / meizu

# 检查参数
CHECK_PARAM() {
    if [ -z "${GAME_SERVER}" ]; then
        echo "服务器名称不能为空"
        exit 1
    fi

    if ! echo "${GAME_SERVER}" | grep -q "^[a-zA-Z0-9]*$"; then
        echo "服务器参数包含非英文数字字符,请重新输入"
        exit 1
    fi

    # 检测是否需要使用XAPK构建模式
    # 对于国际服务器（EN、JP、KR）和TW服务器，使用XAPK模式
    # 这些服务器通常通过apkeep直接下载，不需要APK_URL参数
    case "${SERVER_UC}" in
        "TW" | "EN" | "JP" | "KR")
            BUILD_TYPE="XAPK"
            DOWNLOAD_MODE="xapk"
            echo "检测到需要使用XAPK构建模式: ${GAME_SERVER}"
            ;;
        "HUAWEI")
            # 华为渠道：走 apkeep 的 AppGallery 源直接取包，不需要 APK_URL
            BUILD_TYPE="APK"
            DOWNLOAD_MODE="huawei"
            echo "使用华为应用市场直取模式: ${GAME_SERVER}（无需填写下载链接）"
            ;;
        "MEIZU")
            # 魅族渠道：走应用商店上架接口拿直链，不需要 APK_URL
            BUILD_TYPE="APK"
            DOWNLOAD_MODE="meizu"
            echo "使用魅族应用商店直取模式: ${GAME_SERVER}（无需填写下载链接）"
            ;;
        *)
            # 其他服务器需要提供APK下载链接
            if [ -z "${APK_URL}" ]; then
                echo "APK下载链接不能为空"
                exit 1
            fi
            BUILD_TYPE="APK"
            DOWNLOAD_MODE="url"
            echo "使用标准APK构建模式: ${GAME_SERVER}"
            ;;
    esac
}

# 设置包名和文件名（XAPK模式使用）
SET_BUNDLE_ID() {
    case "${SERVER_UC}" in
        "TW")
            GAME_BUNDLE_ID="com.hkmanjuu.azurlane.gp"
            ;;
        "EN")
            GAME_BUNDLE_ID="com.YoStarEN.AzurLane"
            ;;
        "JP")
            GAME_BUNDLE_ID="com.YoStarJP.AzurLane"
            ;;
        "KR")
            GAME_BUNDLE_ID="kr.txwy.and.blhx"
            ;;
    esac
    APK_FILENAME="${GAME_BUNDLE_ID}.apk"
    echo "已设置包名为: ${GAME_BUNDLE_ID}"
}

# 下载apkeep（XAPK模式使用）
DOWNLOAD_APKEEP() {
    local OWNER="EFForg"
    local REPO="apkeep"
    local LIB_PLATFORM="x86_64-unknown-linux-gnu"
    local FILENAME="apkeep"

    echo "正在下载apkeep工具..."
    local API_RESPONSE=$(curl -s "https://api.github.com/repos/${OWNER}/${REPO}/releases/tags/1.0.0")
    local DOWNLOAD_LINK=$(echo "${API_RESPONSE}" | jq -r ".assets[] | select(.name | contains(\"${LIB_PLATFORM}\")) | .browser_download_url" | head -n 1)
    if [ -z "${DOWNLOAD_LINK}" ] || [ "${DOWNLOAD_LINK}" == "null" ]; then
        echo "无法找到Apkeep下载链接"
        exit 1
    fi

    curl -L -o "${DOWNLOAD_DIR}/${FILENAME}" "${DOWNLOAD_LINK}"
    if [ $? -eq 0 ]; then
        echo "Apkeep下载成功！文件保存至：${DOWNLOAD_DIR}/${FILENAME}"
        chmod +x "${DOWNLOAD_DIR}/${FILENAME}"
    else
        echo "Apkeep下载失败，请重试"
        exit 1
    fi
}

# 下载ApkTool
DOWNLOAD_APKTOOL() {
    local OWNER="iBotPeaches"
    local REPO="Apktool"
    local FILENAME="apktool.jar"
    local DOWNLOAD_LINK=""
    local FIXED_TAG=""

    echo "正在下载Apktool..."
    # 修复TW在新版Apktool反编译 Androidmanifest.xml 时报错：固定版本
    if [ "${SERVER_UC}" == "TW" ]; then
        FIXED_TAG="v2.12.1"
    fi

    if [ -n "${FIXED_TAG}" ]; then
        DOWNLOAD_LINK="https://github.com/${OWNER}/${REPO}/releases/download/${FIXED_TAG}/apktool_${FIXED_TAG#v}.jar"
    else
        local API_RESPONSE=""
        # 先走 API；带上 token 可以避开匿名 60 次/小时的限流
        if [ -n "${GITHUB_TOKEN}" ]; then
            API_RESPONSE=$(curl -s -H "Authorization: Bearer ${GITHUB_TOKEN}" "https://api.github.com/repos/${OWNER}/${REPO}/releases/latest")
        else
            API_RESPONSE=$(curl -s "https://api.github.com/repos/${OWNER}/${REPO}/releases/latest")
        fi
        DOWNLOAD_LINK=$(printf '%s' "${API_RESPONSE}" | jq -r '[.assets[]? | select(.name | endswith(".jar")) | .browser_download_url] | first // empty' 2>/dev/null)
        # API 被限流或结构变了（assets 为 null）时，改用 releases/latest 的重定向自己拼地址
        if [ -z "${DOWNLOAD_LINK}" ] || [ "${DOWNLOAD_LINK}" = "null" ]; then
            local LATEST_TAG
            LATEST_TAG=$(curl -sI "https://github.com/${OWNER}/${REPO}/releases/latest" | tr -d '\r' | awk -F'/tag/' 'tolower($1) ~ /^location:/ {print $2; exit}')
            if [ -n "${LATEST_TAG}" ]; then
                DOWNLOAD_LINK="https://github.com/${OWNER}/${REPO}/releases/download/${LATEST_TAG}/apktool_${LATEST_TAG#v}.jar"
            fi
        fi
    fi

    if [ -z "${DOWNLOAD_LINK}" ] || [ "${DOWNLOAD_LINK}" = "null" ]; then
        echo "无法找到Apktool下载链接"
        exit 1
    fi
    echo "Apktool下载地址：${DOWNLOAD_LINK}"

    if curl -fsSL -o "${DOWNLOAD_DIR}/${FILENAME}" "${DOWNLOAD_LINK}"; then
        echo "Apktool下载成功！文件保存至：${DOWNLOAD_DIR}/${FILENAME}"
    else
        echo "Apktool下载失败，请重试"
        exit 1
    fi
}

# 下载 Mod Patch 文件并解压
DOWNLOAD_MOD_MENU() {
    local OWNER="JMBQ01"
    local REPO="azurlan"
    local FILENAME="MOD_MENU.rar"

    echo "正在下载MOD补丁..."
    # api.github.com 对未认证请求只给 60 次/小时，runner 是共享 IP，很容易被打回来；
    # 打回来时返回的是 {"message": ...}，里面没有 assets，jq 就报 Cannot iterate over null。
    # 这里带上 token，并把 HTTP 状态码打出来，别让人对着 null 猜。
    local API_AUTH=()
    if [ -n "${GITHUB_TOKEN:-}" ]; then
        API_AUTH=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
    fi
    local API_FILE="/tmp/jmbq_release.json"
    local HTTP_CODE=$(curl -s --max-time 60 ${API_AUTH[@]+"${API_AUTH[@]}"} \
        -o "${API_FILE}" -w "%{http_code}" \
        "https://api.github.com/repos/${OWNER}/${REPO}/releases/latest")
    local API_RESPONSE=$(cat "${API_FILE}" 2>/dev/null)
    if [ "${HTTP_CODE}" != "200" ]; then
        echo "拉取 MOD 发布信息失败（HTTP ${HTTP_CODE}）：$(printf '%s' "${API_RESPONSE}" | head -c 300)"
        exit 1
    fi
    local JMBQ_VERSION=$(printf '%s' "${API_RESPONSE}" | jq -r '.tag_name // "unknown"')
    echo "MOD 补丁版本：${JMBQ_VERSION}"

    # 修改：查找name中含有.rar的文件，而不是直接使用第一个assets
    local DOWNLOAD_LINK=$(printf '%s' "${API_RESPONSE}" | jq -r '.assets[]? | select(.name | contains(".rar")) | .browser_download_url' | head -n 1)

    if [ -z "${DOWNLOAD_LINK}" ] || [ "${DOWNLOAD_LINK}" == "null" ]; then
        # 修改：查找name中含有.zip的文件，避免后缀不一致导致的无法获取链接
        FILENAME="MOD_MENU.zip"
        DOWNLOAD_LINK=$(printf '%s' "${API_RESPONSE}" | jq -r '.assets[]? | select(.name | contains(".zip")) | .browser_download_url' | head -n 1)
        if [ -z "${DOWNLOAD_LINK}" ] || [ "${DOWNLOAD_LINK}" == "null" ]; then
            echo "无法获取MOD Patch文件下载链接（版本 ${JMBQ_VERSION}）"
            exit 1
        fi
    fi

    curl -L -o "${DOWNLOAD_DIR}/${FILENAME}" "${DOWNLOAD_LINK}"
    if [ $? -eq 0 ]; then
        echo "补丁下载成功！文件保存至：${DOWNLOAD_DIR}/${FILENAME}"
    else
        echo "补丁下载失败，请重试"
        exit 1
    fi

    if command -v 7z &> /dev/null; then
        7z x -y "${DOWNLOAD_DIR}/${FILENAME}" -o"${DOWNLOAD_DIR}/JMBQ"
    else
        echo "错误: 未找到7z工具，无法解压！"
        exit 1
    fi
    
    if [ $? -ne 0 ]; then
        echo "错误: 解压 ${FILENAME} 失败！"
        exit 1
    fi
    echo "JMBQ目录内容:"  
    ls -la "${DOWNLOAD_DIR}/JMBQ" 2>/dev/null || echo "无法列出目录内容"

    echo "JMBQ_VERSION=${JMBQ_VERSION}" >> "${GITHUB_ENV}"
}

# 分段并发下载：对单连接限速的 CDN 有效，每段独立续传，容忍中途断流
DOWNLOAD_SEGMENTED() {
    local URL="$1" OUT="$2" UA="$3" TOTAL="$4" SEGS="${5:-4}"
    local DIR="${OUT}.segs"
    local CHUNK=$(( (TOTAL + SEGS - 1) / SEGS ))
    local I S E START_SEC PIDS=() FAIL=0 SZ

    rm -rf "${DIR}"
    mkdir -p "${DIR}"
    START_SEC=$(date +%s)

    for I in $(seq 0 $((SEGS - 1))); do
        S=$(( I * CHUNK ))
        E=$(( S + CHUNK - 1 ))
        [ ${E} -ge ${TOTAL} ] && E=$(( TOTAL - 1 ))
        (
            F="${DIR}/part$(printf '%02d' ${I})"
            WANT=$(( E - S + 1 ))
            : > "${F}"
            for T in 1 2 3 4 5 6 7 8 9 10 11 12; do
                HAVE=$(stat -c%s "${F}" 2>/dev/null || echo 0)
                [ "${HAVE}" -ge "${WANT}" ] && break
                TMP="${F}.tmp"
                # 低速保护：20KB/s 撑过 30 秒就断开重连，别在假死连接上干等 max-time
                curl -s --connect-timeout 20 --max-time 600 \
                    --speed-limit 20480 --speed-time 30 \
                    -A "${UA}" -r $((S + HAVE))-${E} -o "${TMP}" "${URL}"
                RC=$?
                GOT=$(stat -c%s "${TMP}" 2>/dev/null || echo 0)
                [ "${GOT}" -gt 0 ] && cat "${TMP}" >> "${F}"
                rm -f "${TMP}"
                [ ${RC} -eq 0 ] && break
                sleep 3
            done
            HAVE=$(stat -c%s "${F}" 2>/dev/null || echo 0)
            echo "  分段$(printf '%02d' ${I})：${HAVE}/${WANT} 字节"
            [ "${HAVE}" -eq "${WANT}" ]
        ) &
        PIDS+=($!)
    done

    # 每 30 秒打一次各段已下量，卡在哪一段一眼能看出来
    (
        while :; do
            for _ in 1 2 3 4 5 6; do sleep 5; done
            LINE=""
            for I in $(seq 0 $((SEGS - 1))); do
                SZ_N=$(stat -c%s "${DIR}/part$(printf '%02d' ${I})" 2>/dev/null || echo 0)
                LINE="${LINE} $(printf '%02d' ${I})=$(( SZ_N / 1048576 ))M"
            done
            echo "  进度${LINE}"
        done
    ) &
    local MON=$!

    for I in "${!PIDS[@]}"; do
        wait "${PIDS[$I]}" || FAIL=1
    done
    kill ${MON} 2>/dev/null
    wait ${MON} 2>/dev/null

    local FILES=()
    for I in $(seq 0 $((SEGS - 1))); do
        FILES+=("${DIR}/part$(printf '%02d' ${I})")
    done
    cat "${FILES[@]}" > "${OUT}" 2>/dev/null
    SZ=$(stat -c%s "${OUT}" 2>/dev/null || echo 0)
    local SECS=$(( $(date +%s) - START_SEC ))
    [ ${SECS} -lt 1 ] && SECS=1
    echo "分段下载结果：${SZ}/${TOTAL} 字节，耗时 ${SECS}s，平均 $(( SZ / SECS / 1024 ))KB/s"
    rm -rf "${DIR}"

    [ ${FAIL} -eq 0 ] && [ "${SZ}" -eq "${TOTAL}" ]
}

# 下载APK（通用函数，根据构建类型执行不同的下载逻辑）
DOWNLOAD_APK() {
    if [ "${DOWNLOAD_MODE}" = "huawei" ]; then
        # 华为渠道：apkeep 本身就支持 AppGallery，不用自己维护接口
        local HUAWEI_ID="com.bilibili.blhx.huawei"
        echo "正在通过 apkeep 从华为应用市场下载 ${HUAWEI_ID}..."
        "${DOWNLOAD_DIR}/apkeep" -a "${HUAWEI_ID}" -d huawei-app-gallery "${DOWNLOAD_DIR}/"
        if [ $? -ne 0 ]; then
            echo "华为渠道包下载失败！"
            exit 1
        fi

        local SRC_APK=$(find "${DOWNLOAD_DIR}" -maxdepth 1 -name "${HUAWEI_ID}*.apk" | head -n 1)
        if [ -z "${SRC_APK}" ]; then
            # 万一下成分包格式，就从里面挑最大的那个 apk
            local SRC_XAPK=$(find "${DOWNLOAD_DIR}" -maxdepth 1 -name "${HUAWEI_ID}*.xapk" | head -n 1)
            if [ -n "${SRC_XAPK}" ]; then
                echo "下载到的是 XAPK，试着提取其中的 APK..."
                mkdir -p "${DOWNLOAD_DIR}/${HUAWEI_ID}_unzip"
                unzip -o "${SRC_XAPK}" -d "${DOWNLOAD_DIR}/${HUAWEI_ID}_unzip" > /dev/null
                local BEST="" BEST_SIZE=0 SZ=0
                for f in "${DOWNLOAD_DIR}/${HUAWEI_ID}_unzip"/*.apk; do
                    [ -f "$f" ] || continue
                    SZ=$(stat -c%s "$f" 2>/dev/null || stat -f%z "$f")
                    if [ "$SZ" -gt "$BEST_SIZE" ]; then BEST="$f"; BEST_SIZE=$SZ; fi
                done
                SRC_APK="$BEST"
            fi
        fi

        if [ -z "${SRC_APK}" ] || [ ! -f "${SRC_APK}" ]; then
            echo "未找到华为渠道包，当前目录内容："
            ls -la "${DOWNLOAD_DIR}"
            exit 1
        fi
        mv -f "${SRC_APK}" "${DOWNLOAD_DIR}/${GAME_SERVER}.apk"
        echo "华为渠道包 [${GAME_SERVER}.apk] 下载完成"
    elif [ "${DOWNLOAD_MODE}" = "meizu" ]; then
        # 魅族渠道：download/url 这个接口不用签名，直接返回带时效签名的直链
        local MEIZU_ID="com.bilibili.blhx.mz"
        local MEIZU_JSON="${DOWNLOAD_DIR}/meizu_resp.json"
        echo "正在请求魅族应用商店直链 ${MEIZU_ID}..."
        curl -fsSL -o "${MEIZU_JSON}" "https://api-store.mlinkapp.com/games/public/download/url?package_name=${MEIZU_ID}"
        if [ $? -ne 0 ]; then
            echo "魅族直链接口请求失败"
            exit 1
        fi

        local MEIZU_URL=$(jq -r '[.. | objects | .download_url? // empty] | first // empty' "${MEIZU_JSON}")
        if [ -z "${MEIZU_URL}" ] || [ "${MEIZU_URL}" = "null" ]; then
            echo "魅族接口没有返回下载直链，返回内容："
            cat "${MEIZU_JSON}"
            exit 1
        fi
        echo "已拿到直链，开始下载..."
        curl -fL -o "${DOWNLOAD_DIR}/${GAME_SERVER}.apk" "${MEIZU_URL}"
        if [ $? -ne 0 ]; then
            echo "魅族渠道包下载失败"
            exit 1
        fi
        rm -f "${MEIZU_JSON}"
        echo "魅族渠道包 [${GAME_SERVER}.apk] 下载完成"
    elif [ "${BUILD_TYPE}" = "XAPK" ]; then
        # XAPK模式下载逻辑
        echo "正在使用apkeep下载XAPK..."
        "${DOWNLOAD_DIR}/apkeep" -a "${GAME_BUNDLE_ID}" "${DOWNLOAD_DIR}/"
        if [ $? -ne 0 ]; then
            echo "XAPK 下载失败！"
            exit 1
        fi
        echo "XAPK [${GAME_BUNDLE_ID}.xapk] 下载成功！"

        echo "当前目录内文件列表:"
        ls -la "${DOWNLOAD_DIR}"
        
        echo "正在从 XAPK 中提取文件..."
        unzip -o "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.xapk" -d "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}"
        if [ $? -ne 0 ]; then
            echo "错误: 解压失败！"
            exit 1
        fi
        mv "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}/${GAME_BUNDLE_ID}.apk" "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.apk"
    else
        # 普通APK模式下载逻辑
        APK_FILENAME="${GAME_SERVER}.apk"
        echo "正在下载APK..."
        echo "目标地址: ${APK_URL}"
        # 4399 的 CDN 只认 4399 客户端 UA，换个 UA 就是 405
        DL_UA="Mozilla/5.0 (Linux; Android 10; SM-G981B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36"
        DL_REF=(-e "https://www.biligame.com/")
        if echo "${APK_URL}" | grep -q "img4399\.com"; then
            DL_UA="4399GameCenter/9.8.3 (Linux; Android 12)"
            DL_REF=()
        fi
        # 360 的 CDN 也不要 biligame 的 referer
        if echo "${APK_URL}" | grep -q "qihucdn\.com"; then
            DL_UA="Mozilla/5.0 (Linux; Android 12)"
            DL_REF=()
        fi
        # 联想乐商店直链在 apks 分片域，也不要 biligame 的 referer
        if echo "${APK_URL}" | grep -qE "lenovomm\.(cn|com)"; then
            DL_UA="Mozilla/5.0 (Linux; Android 12)"
            DL_REF=()
        fi
        # 应用宝的 dd.qq.com CDN 同样不吃 referer
        if echo "${APK_URL}" | grep -q "dd\.qq\.com"; then
            DL_UA="Mozilla/5.0 (Linux; Android 12)"
            DL_REF=()
        fi
        # 九游的 downali 直链走阿里 OSS，也不要 biligame 的 referer
        if echo "${APK_URL}" | grep -q "downali\.9game\.cn"; then
            DL_UA="Mozilla/5.0 (Linux; Android 12)"
            DL_REF=()
        fi
        # runner 出境到国内 CDN，单连接常被限速，4399 这条尤其慢：
        # 大包改成 4 段并发取、每段各自续传，最后拼接；拿不到大小或拼不齐就回退单连接
        local SEG_DONE=0
        if echo "${APK_URL}" | grep -q "img4399\.com"; then
            local DL_TOTAL=$(curl -s -o /dev/null -D - --max-time 60 -A "${DL_UA}" "${DL_REF[@]}" -r 0-0 "${APK_URL}" \
                | tr -d '\r' | grep -i '^content-range:' | sed -E 's#.*/##')
            case "${DL_TOTAL}" in
                ''|*[!0-9]*)
                    echo "拿不到远端大小（${DL_TOTAL:-空}），走单连接下载"
                    ;;
                *)
                    if [ "${DL_TOTAL}" -gt 104857600 ]; then
                        echo "远端总长 ${DL_TOTAL} 字节，走 4 段并发下载"
                        if DOWNLOAD_SEGMENTED "${APK_URL}" "${DOWNLOAD_DIR}/${APK_FILENAME}" "${DL_UA}" "${DL_TOTAL}" 4; then
                            SEG_DONE=1
                        else
                            echo "分段下载没凑齐，回退单连接续传"
                            rm -f "${DOWNLOAD_DIR}/${APK_FILENAME}"
                        fi
                    fi
                    ;;
            esac
        fi

        if [ ${SEG_DONE} -eq 0 ]; then
        # 整包动辄 1.9G，CDN 常在中途断流（rc=18 少几 MB），所以断点续传重试。
        # 应用宝有两套 dd.qq.com CDN 域名，runner 出境时未必都通（rc=28 全是 HTTP=000），
        # 两个域名轮着试，谁通走谁。
        local DL_RC=0
        local DL_OK=0
        local DL_TRY
        local -a DL_URLS=("${APK_URL}")
        if echo "${APK_URL}" | grep -q "//imtt2\.dd\.qq\.com/"; then
            DL_URLS+=("$(printf '%s' "${APK_URL}" | sed 's#//imtt2\.dd\.qq\.com/#//imtt.dd.qq.com/#')")
        elif echo "${APK_URL}" | grep -q "//imtt\.dd\.qq\.com/"; then
            DL_URLS+=("$(printf '%s' "${APK_URL}" | sed 's#//imtt\.dd\.qq\.com/#//imtt2.dd.qq.com/#')")
        fi
        if [ ${#DL_URLS[@]} -gt 1 ]; then
            echo "检测到应用宝 CDN，备用地址：${DL_URLS[1]}"
        fi
        for DL_TRY in 1 2 3 4 5 6 7 8; do
            local DL_URL=${DL_URLS[$(( (DL_TRY - 1) % ${#DL_URLS[@]} ))]}
            echo "第 ${DL_TRY} 轮下载：${DL_URL}"
            curl -L -C - --retry 2 --retry-all-errors --retry-delay 5 \
                --connect-timeout 60 --speed-limit 10240 --speed-time 120 \
                -A "${DL_UA}" \
                "${DL_REF[@]}" \
                -w "\nHTTP=%{http_code} SIZE=%{size_download} FINAL=%{url_effective}\n" \
                -o "${DOWNLOAD_DIR}/${APK_FILENAME}" "${DL_URL}"
            DL_RC=$?
            local DL_NOW=$(stat -c%s "${DOWNLOAD_DIR}/${APK_FILENAME}" 2>/dev/null || echo 0)
            if [ ${DL_RC} -eq 0 ]; then
                DL_OK=1
                break
            fi
            echo "第 ${DL_TRY} 轮下载中断 rc=${DL_RC}，已落盘 ${DL_NOW} 字节，8 秒后续传"
            sleep 8
        done
        if [ ${DL_OK} -ne 1 ]; then
            echo "APK下载失败 rc=${DL_RC}（续传 8 轮仍未完成）"
            exit 1
        fi
        fi
        local SZ=$(stat -c%s "${DOWNLOAD_DIR}/${APK_FILENAME}" 2>/dev/null || echo 0)
        if [ "${SZ}" -lt 104857600 ]; then
            echo "!!! 下载内容过小（${SZ} 字节），服务器实际返回的是："
            head -c 600 "${DOWNLOAD_DIR}/${APK_FILENAME}" | cat -v
            echo
            echo "!!! 没拿到有效安装包"
            exit 1
        fi
        echo "APK [${APK_FILENAME}] 下载完成（${SZ} 字节）"
    fi
}

# 删除原始XAPK（XAPK模式使用）
DELETE_ORGINAL_XAPK() {
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        echo "删除原始XAPK文件..."
        rm -rf "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.xapk"
    fi
}

# 验证APK
VERIFY_APK() {
    local APK_TO_VERIFY
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        APK_TO_VERIFY="${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.apk"
    else
        APK_TO_VERIFY="${DOWNLOAD_DIR}/${GAME_SERVER}.apk"
    fi
    
    echo "正在验证APK: ${APK_TO_VERIFY}"
    [ ! -f "${APK_TO_VERIFY}" ] && { echo "APK文件未找到"; exit 1; }
    
    local FILE_SIZE=$(stat -f%z "${APK_TO_VERIFY}" 2>/dev/null || stat -c%s "${APK_TO_VERIFY}" 2>/dev/null)
    [ "${FILE_SIZE}" -lt 1024 ] && { echo "APK文件大小异常"; exit 1; }
    unzip -t "${APK_TO_VERIFY}" >/dev/null 2>&1 || { echo "APK文件损坏"; exit 1; }
    echo "APK验证通过"
}

# APK 解包
DECODE_APK() {
    local APK_TO_DECODE
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        APK_TO_DECODE="${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.apk"
    else
        APK_TO_DECODE="${DOWNLOAD_DIR}/${GAME_SERVER}.apk"
    fi
    
    echo "APK反编译: ${APK_TO_DECODE}"
    java -jar "${DOWNLOAD_DIR}/apktool.jar" d -f "${APK_TO_DECODE}" -o "${DOWNLOAD_DIR}/DECODE_Output"
    if [ $? -ne 0 ]; then
        echo "错误: APK 反编译失败！"
        exit 1
    fi
    echo "反编译完成。"
}

# 删除源APK
DELETE_ORGINAL_APK() {
    local APK_TO_DELETE
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        APK_TO_DELETE="${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.apk"
    else
        APK_TO_DELETE="${DOWNLOAD_DIR}/${GAME_SERVER}.apk"
    fi
    
    echo "删除原始APK文件..."
    rm -rf "${APK_TO_DELETE}"
}

# 合入MOD
PATCH_APK() {
    echo "正在合入MOD补丁..."
    cp -r "${DOWNLOAD_DIR}/JMBQ/assets/." "${DOWNLOAD_DIR}/DECODE_Output/assets/"
    if [ $? -ne 0 ]; then
        echo "错误: 复制资源文件失败！"
        exit 1
    fi
    echo "复制资源文件完成"

    local MAX_CLASS_NUM=$(find "${DOWNLOAD_DIR}/DECODE_Output/" -maxdepth 1 -type d -name "smali_classes*" 2>/dev/null | sed 's/.*smali_classes//' | sort -n | tail -1)
    MAX_CLASS_NUM=${MAX_CLASS_NUM:-3}
    local NEW_CLASS_NUM=$((MAX_CLASS_NUM + 1))
    local NEW_SMALI_DIR="smali_classes${NEW_CLASS_NUM}"
    
    # 移除maxdepth限制，确保能找到所有smali_classes目录
    local SRC_DIR=$(find "${DOWNLOAD_DIR}/JMBQ" -type d -name "smali_classes*" 2>/dev/null | head -1)

    if [ -z "${SRC_DIR}" ]; then
        # 添加详细的错误信息，显示JMBQ目录结构
        echo "错误: MOD 补丁目录中未找到 smali_classes 目录！"
        echo "JMBQ目录内容:"  
        ls -la "${DOWNLOAD_DIR}/JMBQ" 2>/dev/null || echo "无法列出目录内容"
        exit 1
    fi
    
    echo "找到MOD补丁目录: ${SRC_DIR}"
    cp -r "${SRC_DIR}" "${DOWNLOAD_DIR}/DECODE_Output/${NEW_SMALI_DIR}" || {
        echo "错误: 复制 smali 文件失败！"
        exit 1
    }
    echo "smali文件复制完成"

    local SMALI_FILE=$(find "${DOWNLOAD_DIR}/DECODE_Output" -type f -name "UnityPlayerActivity.smali")
    if [ -z "${SMALI_FILE}" ]; then
        echo "错误: UnityPlayerActivity.smali 文件未找到！"
        exit 1
    fi
    echo "已找到 UnityPlayerActivity.smali 文件，路径为: ${SMALI_FILE}"

    local LINE_NUM=$(grep -n ".method public constructor <init>()V" "${SMALI_FILE}" | cut -d: -f1)
    [ -z "${LINE_NUM}" ] && {
        echo "未找到构造函数"
        exit 1
    }

    echo "正在修改 ${SMALI_FILE} 文件..."
    sed -i -e "/\.method public constructor <init>()V/,/\.end method/{" \
           -e "/\.locals 0/a\    invoke-static {}, Lcom/android/support/Main;->Start()V" \
           -e "}" "${SMALI_FILE}" || {
        echo "错误：添加smali代码失败，请检查文件路径、权限或文件内容格式。"
        exit 1
    }
    echo "smali代码添加成功！"

    echo "正在修改 AndroidManifest.xml 文件..."
    local MANIFEST_FILE="${DOWNLOAD_DIR}/DECODE_Output/AndroidManifest.xml"
    sed -i 's#</application>#    <service android:name="com.android.support.Launcher" android:enabled="true" android:exported="false" android:stopWithTask="true"/>\n    </application>\n    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/>#' "${MANIFEST_FILE}" || {
        echo "错误：修改 AndroidManifest.xml 文件失败，请检查文件路径、权限或文件内容格式。"
        exit 1
    }
    echo "修改成功！"
    echo "补丁完成。"
}

# 注入MT文件提供器
INJECT_MT_PROVIDER() {
    echo "正在注入 MTDataFilesProvider..."
    local TARGET_DIR="${DOWNLOAD_DIR}/DECODE_Output"
    local MANIFEST_FILE="${TARGET_DIR}/AndroidManifest.xml"
    
    # 检查清单文件是否存在，防止路径错误
    if [ ! -f "${MANIFEST_FILE}" ]; then
        echo "错误：找不到 ${MANIFEST_FILE}，解包可能失败或路径不匹配！"
        return 1
    fi
    
    # 1. 自动获取包名（如果是XAPK则使用预设，如果是APK则从清单提取）
    local CURRENT_PKG=""
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        CURRENT_PKG="${GAME_BUNDLE_ID}"
    else
        CURRENT_PKG=$(grep -oP 'package="\K[^"]+' "${MANIFEST_FILE}")
    fi

    if [ -z "${CURRENT_PKG}" ]; then
        echo "无法识别包名，取消注入"
        return 1
    fi
    echo "识别到目标包名: ${CURRENT_PKG}"

    # 2. 拷贝 Smali 文件 (保持 bin/mt/file/content/ 结构)
    mkdir -p "${TARGET_DIR}/smali"
    if [ ! -d "MTDataFilesProvider/bin" ]; then
        echo "未找到 MTDataFilesProvider/bin 目录，请检查路径"
        return 1
    fi
    
    # 统一放进「现有最大 smali_classes 编号 + 1」的新目录：
    # 原 dex（classes2 等）可能已经贴着 64K 方法引用上限，塞进去会让回编报
    # "Unsigned short value out of range"（EN 包就是这样挂的），新目录是空的，安全。
    local MAX_CLASS_NUM=$(find "${TARGET_DIR}" -maxdepth 1 -type d -name "smali_classes*" 2>/dev/null | sed 's/.*smali_classes//' | sort -n | tail -1)
    MAX_CLASS_NUM=${MAX_CLASS_NUM:-1}
    local NEW_SMALI_DIR="smali_classes$((MAX_CLASS_NUM + 1))"
    mkdir -p "${TARGET_DIR}/${NEW_SMALI_DIR}"
    cp -r "MTDataFilesProvider/bin" "${TARGET_DIR}/${NEW_SMALI_DIR}/" || {
        echo "错误: MT 文件提供器拷贝失败！"
        return 1
    }
    echo "Smali 文件成功拷贝至 ${NEW_SMALI_DIR} (避开 64K 上限)"
    
    # 3. 修改 AndroidManifest.xml
    if grep -q "MTDataFilesProvider" "${MANIFEST_FILE}"; then
        echo "已存在 MT 组件，跳过修改"
    else
        local PROVIDER_XML="<provider android:name=\"bin.mt.file.content.MTDataFilesProvider\" android:authorities=\"${CURRENT_PKG}.MTDataFilesProvider\" android:exported=\"true\" android:grantUriPermissions=\"true\" android:permission=\"android.permission.MANAGE_DOCUMENTS\"><intent-filter><action android:name=\"android.content.action.DOCUMENTS_PROVIDER\"/></intent-filter></provider>"
        local ACTIVITY_XML="<activity android:name=\"bin.mt.file.content.MTDataFilesWakeUpActivity\" android:exported=\"true\" android:excludeFromRecents=\"true\" android:theme=\"@android:style/Theme.Translucent.NoTitleBar\" />"
        
        sed -i "s|</application>|${PROVIDER_XML}${ACTIVITY_XML}</application>|g" "${MANIFEST_FILE}"
        echo "AndroidManifest.xml 注入完成"

        # 二次校验是否注入成功
        if grep -q "MTDataFilesProvider" "${MANIFEST_FILE}"; then
            echo "AndroidManifest.xml 注入成功！"
        else
            echo "AndroidManifest.xml 注入失败！"
            return 1
        fi
    fi
}

# 打包APK
BUILD_APK() {
    local OUTPUT_APK
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        OUTPUT_APK="${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.apk"
    else
        OUTPUT_APK="${DOWNLOAD_DIR}/${GAME_SERVER}.apk"
    fi
    
    echo "正在重新构建已打补丁的 APK 文件: ${OUTPUT_APK}"
    java -jar "${DOWNLOAD_DIR}/apktool.jar" b -f "${DOWNLOAD_DIR}/DECODE_Output" -o "${OUTPUT_APK}"
    if [ $? -ne 0 ]; then
        echo "错误: APK 构建失败！"
        exit 1
    fi
    echo "APK 构建成功"
}

# 优化并签名APK
OPTIMIZE_AND_SIGN_APK() {
    export PATH=${PATH}:${BUILD_TOOLS_DIR}
    local KEY_DIR="${DOWNLOAD_DIR}/key/"
    local PRIVATE_KEY="${KEY_DIR}testkey.pk8"
    local CERTIFICATE="${KEY_DIR}testkey.x509.pem"
    local INPUT_APK
    local UNSIGNED_APK
    local FINAL_APK
    
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        INPUT_APK="${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.apk"
        UNSIGNED_APK="${GAME_BUNDLE_ID}.unsigned.apk"
    else
        INPUT_APK="${DOWNLOAD_DIR}/${GAME_SERVER}.apk"
        UNSIGNED_APK="${GAME_SERVER}.unsigned.apk"
    fi
    
    local OUTPUT_APK="${DOWNLOAD_DIR}/${UNSIGNED_APK}"
    local FINAL_APK="${INPUT_APK}"

    if [ ! -f "${INPUT_APK}" ]; then
        echo "错误：找不到输入APK文件: ${INPUT_APK}"
        exit 1
    fi

    if [ ! -f "${PRIVATE_KEY}" ] || [ ! -f "${CERTIFICATE}" ]; then
        echo "错误：找不到签名密钥文件"
        echo "请确保以下文件存在："
        echo "  - ${PRIVATE_KEY}"
        echo "  - ${CERTIFICATE}"
        exit 1
    else
        echo "已找到签名密钥："
        echo "  - ${PRIVATE_KEY}"
        echo "  - ${CERTIFICATE}"
    fi

    echo "正在优化APK..."
    if zipalign -f 4 "${INPUT_APK}" "${OUTPUT_APK}"; then
        echo "优化成功"
        rm "${INPUT_APK}"

        echo "正在签名APK..."
        if apksigner sign --key "${PRIVATE_KEY}" --cert "${CERTIFICATE}" "${OUTPUT_APK}"; then
            echo "签名成功"
            mv "${OUTPUT_APK}" "${FINAL_APK}"
        else
            echo "签名失败"
            exit 1
        fi
    else
        echo "优化失败"
        exit 1
    fi
}

# 获取并传回游戏版本
GET_GAME_VERSION() {
    local APK_TO_CHECK
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        APK_TO_CHECK="${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.apk"
    else
        APK_TO_CHECK="${DOWNLOAD_DIR}/${GAME_SERVER}.apk"
    fi
    
    if [ -f "${APK_TO_CHECK}" ]; then
        if [ -f "${AAPT_PATH}" ]; then
            GAME_VERSION=$("${AAPT_PATH}" dump badging "${APK_TO_CHECK}" | grep "versionName" | sed "s/.*versionName='\([^']*\)'.*/\1/" | head -1)
            if [ -z "${GAME_VERSION}" ] || [ "${GAME_VERSION}" = "''" ]; then
                GAME_VERSION="未知"
                echo "警告：无法从APK提取版本信息"
            fi
        else
            echo "错误：找不到aapt工具: ${AAPT_PATH}"
        fi
    else
        echo "错误：APK文件不存在: ${APK_TO_CHECK}"
    fi
    echo "VERSION=${GAME_VERSION}" >> "${GITHUB_ENV}"
    echo "游戏版本: ${GAME_VERSION}"
}

# 重命名APK（APK模式使用）
RENAME_APK() {
    if [ "${BUILD_TYPE}" = "APK" ] && [ -f "${DOWNLOAD_DIR}/${GAME_SERVER}.apk" ]; then
        if [ -f "${AAPT_PATH}" ]; then
            PACKAGE_NAME=$("${AAPT_PATH}" dump badging "${DOWNLOAD_DIR}/${GAME_SERVER}.apk" | grep "package: name=" | cut -d"'" -f2 | head -1)
            if [ -z "${PACKAGE_NAME}" ] || [ "${PACKAGE_NAME}" = "''" ]; then
                PACKAGE_NAME="${GAME_SERVER}"
                echo "警告：无法从APK提取包名，使用服务器名称作为包名"
            fi
            mv "${DOWNLOAD_DIR}/${GAME_SERVER}.apk" "${DOWNLOAD_DIR}/${PACKAGE_NAME}.apk"
            echo "重命名成功 [${PACKAGE_NAME}.apk]"
        else
            echo "错误：找不到aapt工具: ${AAPT_PATH}"
        fi
    fi
}

# 移动修改后的APK到源目录并重新打包XAPK（XAPK模式使用）
REPACK_XAPK() {
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        echo "正在重新打包XAPK..."
        mkdir -p "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}"
        mv -f "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.apk" "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}/${GAME_BUNDLE_ID}.apk"
        cd "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}" && zip -r "${GAME_BUNDLE_ID}.xapk" *
        cd - > /dev/null
        mv "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}/${GAME_BUNDLE_ID}.xapk" "${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.xapk"
        echo "XAPK重新打包完成"
    fi
}

# 生成7z分卷压缩包
CREATE_SPLIT_ARCHIVES() {
    local FINAL_FILE
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        FINAL_FILE="${DOWNLOAD_DIR}/${GAME_BUNDLE_ID}.xapk"
    else
        if [ -f "${DOWNLOAD_DIR}/${PACKAGE_NAME}.apk" ]; then
            FINAL_FILE="${DOWNLOAD_DIR}/${PACKAGE_NAME}.apk"
        else
            FINAL_FILE="${DOWNLOAD_DIR}/${GAME_SERVER}.apk"
        fi
    fi
    
    if [ ! -f "${FINAL_FILE}" ]; then
        echo "错误: 最终文件未找到: ${FINAL_FILE}"
        exit 1
    fi
    echo "正在压缩 ${FINAL_FILE}"
    rm -f "${GAME_SERVER}-V.${GAME_VERSION}.7z" "${GAME_SERVER}-V.${GAME_VERSION}.7z."* 2>/dev/null || true
    7z a "${GAME_SERVER}-V.${GAME_VERSION}.7z" "${FINAL_FILE}" || {
        echo "错误: 7z 压缩失败！"
        exit 1
    }
    local OUT_SIZE
    OUT_SIZE=$(stat -c%s "${GAME_SERVER}-V.${GAME_VERSION}.7z" 2>/dev/null || echo 0)
    # GitHub Release 单个附件上限 2GB，超过才退回分卷
    if [ "${OUT_SIZE}" -gt 2000000000 ]; then
        echo "单包 ${OUT_SIZE} 字节，超过 GitHub 2GB 上限，改为 800M 分卷"
        rm -f "${GAME_SERVER}-V.${GAME_VERSION}.7z"
        7z a -v800M "${GAME_SERVER}-V.${GAME_VERSION}.7z" "${FINAL_FILE}" || {
            echo "错误: 7z 分卷压缩失败！"
            exit 1
        }
        echo "分卷压缩完成: ${GAME_SERVER}-V.${GAME_VERSION}.7z.*"
    else
        echo "单包压缩完成: ${GAME_SERVER}-V.${GAME_VERSION}.7z（${OUT_SIZE} 字节）"
    fi
}

# 打印Logo
PRINT_LOGO() {
    cat << "EOF"

 ________  ________  ___  ___  ________  ___       ________  ________   _______              ___  _____ ______   ________  ________      
|\   __  \|\_____  \|\  \|\  \|\   __  \|\  \     |\   __  \|\   ___  \|\  ___ \            |\  \|\   _ \  _   \|\   __  \|\   __  \     
\ \  \|\  \\___/  /\ \  \\  \ \  \|\  \ \  \    \ \  \|\  \ \  \\ \  \ \   __/|           \ \  \ \  \\__\ \  \ \  \|\ /\ \  \|\  \    
 \ \   __  \   /  / /\ \  \\  \ \   _  _\ \  \    \ \   __  \ \  \\ \  \ \  \_|/__       __ \ \  \ \  \\|__| \  \ \   __  \ \  \\  \\  
  \ \  \ \  \ /  /_/__\ \  \\  \ \  \\  \\ \  \____\ \  \ \  \ \  \\ \  \ \  \_|\ \     |\  \\\_\  \ \  \    \ \  \ \  \|\  \ \  \\  \\  
   \ \__\ \__\\________\ \_______\ \__\\ _\\ \_______\ \__\ \__\ \__\\ \__\ \_______\    \ \________\ \__\    \ \__\ \_______\ \_____  \ 
    \|__|\|__\|\|_______|\|_______|\|__|\|__\|_______|\|__|\|__|\|__| \|__\|_______|     \|________|\|__|     \|__\|_______|\|___| \__\
                                                                                                                                    \|__|
                                                                                                                                         
                                                                                                                                                                                                 
EOF
}

# 主执行函数
main() {
    PRINT_LOGO
    CHECK_PARAM
    
    # 根据构建类型执行不同的流程
    if [ "${BUILD_TYPE}" = "XAPK" ]; then
        # XAPK构建流程
        SET_BUNDLE_ID
        DOWNLOAD_APKEEP
        DOWNLOAD_APKTOOL
        DOWNLOAD_MOD_MENU
        DOWNLOAD_APK
        DELETE_ORGINAL_XAPK
        VERIFY_APK
        DECODE_APK
        DELETE_ORGINAL_APK
        PATCH_APK
        INJECT_MT_PROVIDER
        BUILD_APK
        OPTIMIZE_AND_SIGN_APK
        GET_GAME_VERSION
        REPACK_XAPK
    else
        # APK构建流程
        # 华为走 apkeep，先把工具下下来（XAPK 流程里本来就有这步）
        if [ "${DOWNLOAD_MODE}" = "huawei" ]; then
            DOWNLOAD_APKEEP
        fi
        DOWNLOAD_APKTOOL
        DOWNLOAD_MOD_MENU
        DOWNLOAD_APK
        VERIFY_APK
        DECODE_APK
        DELETE_ORGINAL_APK
        PATCH_APK
        INJECT_MT_PROVIDER
        BUILD_APK
        OPTIMIZE_AND_SIGN_APK
        GET_GAME_VERSION
        RENAME_APK
    fi
    
    # 共同的后续步骤
    CREATE_SPLIT_ARCHIVES
    echo "构建完成！构建类型: ${BUILD_TYPE}"
}

# 执行主函数
main
