# 起一个手机能连到的 Host

[English](setup_host.md) | 中文

桌面 App 打开的那个 GUI 只监听 `127.0.0.1`，手机连不上。要让手机看得见，需要**故意改三处**。

## 1. 绑定一个具体的局域网地址

```sh
dsh --profile web --no-open --host 10.13.146.32 --port 3080
```

`--host` 只接受一个具体的本地地址字面量。通配符（`0.0.0.0`、`::`）在加载阶段就被拒绝，
所以"监听所有网卡"这个选项不存在——你得明确写出打算服务哪个网络接口。

怎么查这个地址：

```sh
ipconfig getifaddr en0      # Wi-Fi
ipconfig getifaddr en1      # 有时是 Ethernet/Thunderbolt
```

## 2. 把这个 authority 声明为可信

```sh
dsh --profile web --no-open --host 10.13.146.32 --port 3080 \
    --trusted-host 10.13.146.32:3080
```

Host 会对**所有** `Host` 头既不是 loopback、也不是自己的绑定地址、也不在 `trustedHosts`
里的请求返回 **403**。在 VPN 后面，手机用的通常是另一个名字，三者都对不上，所以只要两边
不一致，这个参数就是必须的。

**403 是这套系统里最容易误读的失败**：看起来像认证问题，但实际上连凭据都没有被检查过。

## 3. 网络不可信时上 TLS

纯 HTTP 无法把会话 cookie 标成 `Secure`，于是启动 token 和 cookie 都是明文传输。家里局域网
可以接受；过 VPN 出口或公共 Wi-Fi 不行。

```sh
dsh --profile web --no-open --host 10.13.146.32 --port 3080 \
    --trusted-host 10.13.146.32:3080 \
    --tls-cert /path/fullchain.pem --tls-key /path/key.pem
```

两个参数是**一个设置**：只给其中一个算用法错误；证书读不了或与私钥不匹配时启动直接失败，
不会悄悄退回 HTTP。

## 从其他子网访问 Host（IPv6）

`--host` 除 IPv4 外也接受 **IPv6 字面量**，而且要**裸写**、不带方括号：

```sh
dsh --profile web --no-open --host fd00::2 --port 3080 \
    --trusted-host "[fd00::2]:3080"
```

注意这里的不对称，不是笔误：`--host` 是绑定地址，用裸字面量；`--trusted-host` 是
authority，用**带方括号**的形式。裸写 IPv6 条目会让 Host 在加载阶段就失败：

```
trustedHosts entry "fd00::2" is not a bare host[:port] authority
```

它打印的 URL 是带方括号的，而**cookie 签的就是这个带方括号的 authority**：

```
dsh web: http://[fd00::2]:3080/?token=...
```

查一个可绑的地址：

```sh
ifconfig | grep inet6          # 这里要忽略 ::1 和 fe80::
```

### IPv6 解决了什么，没解决什么

它解决的是 **NAT**，不是**路由**。两台机器在不同 IPv4 子网连不上，通常是因为一侧在 NAT
后面或者没有路由；只有**两端都真的有可路由地址**时，IPv6 才帮得上。地址分三类，手机能用的
只有后两类：

| 地址类型 | 范围 | 手机能用吗 |
|---|---|---|
| 链路本地 | `fe80::/10` | **不能**。它不出一个链路，作用域 id（`%en0`）在另一台设备上没有意义。App 在配对阶段就拒绝，不会让它超时。 |
| ULA | `fd00::/8` | 能，前提是同一站点内路由它——VPN 或开了 IPv6 的家用路由器都属此类。 |
| 全局 | `2001:…` | 能，取决于中间防火墙。 |

如果两台机器在同一个 VPN 里，ULA 通常是最优选择：换网络时它不变，也不需要把任何东西暴露到公网。

### 防火墙

macOS 对**每个应用**单独拦截入站连接。如果 Host 在本机访问正常、手机却超时，先看
「系统设置 → 网络 → 防火墙」，别急着怀疑地址写错。

## 配对

启动那行里带着一次性 token：

```
dsh web: http://10.13.146.32:3080/?token=...
```

把**整行**粘进 App。token 只打印一次，也绝不会进入模型的上下文；系统里没有长期有效的配对码，
所以 token 丢了就意味着重启 Host。

## 在动手机之前，先用 Mac 验证

```sh
# 应该返回 302 并带 Set-Cookie，而不是 403/401。
curl -i "http://10.13.146.32:3080/connect?token=<token>&interactions=answer"
```

这里出现 403 说明是**信任围栏**的问题，不是 token。先修 `--trusted-host`。

## Cookie 会过期，而且没有登出

会话 cookie 默认有效 30 天。Harness **没有登出端点**：要吊销就删掉凭据记录并重启 Host。
因此 App 应该把过期理解为"重新配对"，而不是"登出"。
