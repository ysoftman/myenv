# colima

- 컨테이너 런타임은 [kiri](https://runkiri.com/) 가 더 좋아서 colima 는 띄우지 않는다.
- `installcolima.sh` 는 launchd 에 `com.ysoftman.colima` 를 등록해 맥 시작시 colima 를 자동 실행한다.
- 자동 실행을 막으려면 plist(`~/Library/LaunchAgents/com.ysoftman.colima.plist`) 는 그대로 두고 launchd 에서 비활성화한다. 비활성화 상태는 재부팅 후에도 유지된다.

```bash
# 자동 실행 비활성화
launchctl disable gui/$(id -u)/com.ysoftman.colima

# 비활성화 확인 (disabled 로 표시)
launchctl print-disabled gui/$(id -u) | rg colima

# 이미 실행중인 colima 중지
colima stop

# 다시 자동 실행하려면
launchctl enable gui/$(id -u)/com.ysoftman.colima
```

- colima 가 필요할 때만 `colima start` 로 직접 띄운다.
- `default/colima.yaml` 은 `installconfig.sh` 에서 `~/.config/colima/default/colima.yaml` 로 링크된다.
