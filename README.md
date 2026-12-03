本项目基于 [`xiaoyaocz/dart_simple_live`](https://github.com/xiaoyaocz/dart_simple_live) 重构，仅供 `Flutter` 学习交流，非官方、无商业用途。


## 项目结构

```text
lib/
  app/               应用入口、站点注册、主题与状态
  models/            Hive 数据模型（含手写 .g.dart 适配器）
  modules/           页面：follow / hot / category / search / live_room / mine
  services/          持久化、账号、备份、链接解析、局域网同步
  view_models/       列表等共享视图模型
  widgets/           磨砂栏、底部面板、提示、卡片等通用组件
packages/
  simple_live_core/  各平台协议、播放地址与弹幕实现
  dart_quickjs/      抖音签名所需的 QuickJS 绑定
integration_test/    设备级集成测试
test/                单元与 widget 测试
tool/                本地真实流冒烟入口
```
## 声明

本项目的所有功能都是基于互联网上公开的资料开发，无任何破解、逆向工程等行为。

本项目仅用于学习交流编程技术，严禁将本项目用于商业目的。如有任何商业行为，均与本项目无关。

如果本项目存在侵犯您的合法权益的情况，请及时与开发者联系，开发者将会及时删除有关内容。