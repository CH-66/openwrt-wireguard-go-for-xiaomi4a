# 说明

本项目基于[seud0nym/openwrt-wireguard-go](https://github.com/seud0nym/openwrt-wireguard-go)修改，原仓库生成的mipsle版本在小米4a千兆版上无法运行，该项目可编译生成可供小米4A（R4A）千兆版固件在用户态下使用wireguard。并且删除了ipk打包

具体设备要求与条件要求详见[openwrt-wireguard-go](https://github.com/seud0nym/openwrt-wireguard-go)

在原版上加入mipsel_24kc架构（小米4A千兆版的架构）
```
GOARCH_ALL="386 amd64 arm arm64 ppc64 ppc64le mips mipsle mips64 mips64le riscv64 s390x mipsel_24kc"
```


# 教程

## 1. 编译
`需要 Go 1.16 及以上版本`

在linux中克隆本项目运行 `./build.sh mipsel_24`，可在项目根目录生成`openwrt-wireguard-go_mipsel_24kc.tgz`

## 2. 运行
在设备上安装请执行:

```
tar -zxvf openwrt-wireguard-go_<ARCH>.tgz -C /
sysctl -e -p /etc/sysctl.d/99-wireguard.conf
```

## 3. 配置

在使用 **`wireguard-go`** 时，由于是**用户态实现**（没有内核模块自动配置逻辑），  
必须 **手动完成接口配置和路由设置**，否则接口虽然存在，但不会真正工作。
1. 启动 **`wireguard-go`** 
	```
	wireguard-go wg0
	```
	或
	```
	wireguard-go -f wg0 # -f 前台运行，不守护进程
	```
	注意即便不加-f 退出终端后wireguard-go wg0可能仍会退出，建议使用nohup后台运行

2. 接口配置和路由设置
	```
	wg setconf wg0 /etc/wireguard/wg0.conf 
	ip link set wg0 up 
	ip addr add 10.0.0.10/24 dev wg0 
	ip route add 10.0.0.0/24 dev wg0
	```

其中10.0.0.10是给接口分配内部虚拟网段 IP（必须与配置文件 `[Interface] Address` 一致）。


### 4. 一键启动配置使用说明
`/etc/init.d/wireguard-go`
```
#!/bin/sh /etc/rc.common
# WireGuard-Go 启动脚本 for OpenWrt
# 自动从配置文件中读取 [Interface] Address
# 支持开机自启与后台守护

START=99
STOP=10

WG_IF="wg0"
WG_CONF="/etc/wireguard/wg0.conf"
WG_BIN="/usr/bin/wireguard-go"
LOG_FILE="/var/log/wireguard-go.log"
WG_ROUTE=""

get_address_from_conf() {
    # 从配置文件中提取 [Interface] Address 字段
    grep -E "^[[:space:]]*Address[[:space:]]*=" "$WG_CONF" 2>/dev/null \
        | head -n1 \
        | cut -d'=' -f2 \
        | tr -d '[:space:]'
}

start() {
    echo "[INFO] 启动 wireguard-go..."

    if pidof wireguard-go >/dev/null 2>&1; then
        echo "[WARN] wireguard-go 已在运行，跳过启动。"
        return 0
    fi

    if [ ! -f "$WG_CONF" ]; then
        echo "[ERROR] 配置文件不存在: $WG_CONF"
        return 1
    fi

    # 启动 wireguard-go 后台守护
    nohup $WG_BIN $WG_IF > $LOG_FILE 2>&1 &
    sleep 1

    # 从配置文件读取 Address
    WG_ADDR=$(get_address_from_conf)
    if [ -z "$WG_ADDR" ]; then
        echo "[ERROR] 未在配置文件中找到 Address= 项"
        return 1
    fi
    echo "[INFO] 检测到地址: $WG_ADDR"

    # 加载配置
    wg setconf $WG_IF $WG_CONF

    # 启用接口
    ip link set $WG_IF up

    # 设置地址（可能有多个，用空格分隔）
    for addr in $WG_ADDR; do
        ip addr add "$addr" dev $WG_IF 2>/dev/null
    done

    # 自动提取网段部分（用于路由）
    WG_ROUTE=$(echo "$WG_ADDR" | awk '{print $1}' | cut -d'/' -f1 | sed 's/[0-9]\{1,3\}$/0/')/24
    ip route add $WG_ROUTE dev $WG_IF 2>/dev/null

    echo "[OK] WireGuard-Go 启动完成"
}

stop() {
    echo "[INFO] 停止 wireguard-go..."
    ip link del $WG_IF 2>/dev/null
    killall wireguard-go 2>/dev/null
    echo "[OK] 已停止 wireguard-go"
}

restart() {
    stop
    sleep 1
    start
}
```

#### 保存文件

`vi /etc/init.d/wireguard-go`

粘贴上面的内容。

#### 赋予执行权限

`chmod +x /etc/init.d/wireguard-go`

#### 启用开机自启

`/etc/init.d/wireguard-go enable`

#### 启动服务

`/etc/init.d/wireguard-go start`