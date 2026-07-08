#!/bin/bash
# Chạy kolla-ansible deploy, hiển thị real-time output VÀ ghi ra file có
# timestamp để phân tích lỗi sau này.
#
# Khuyến nghị: chạy bên trong `screen`/`tmux` session để không mất tiến trình
# nếu SSH bị rớt giữa chừng:
#   screen -S kolla-deploy
#   ./deploy-with-logging.sh
#   (Ctrl+A, D để detach; screen -r kolla-deploy để reattach)
set -euo pipefail

VENV_PATH="${HOME}/kolla-venv"
INVENTORY="${HOME}/multinode"
LOGFILE="${HOME}/deploy-$(date +%Y%m%d-%H%M%S).log"

echo "Log sẽ được ghi vào: ${LOGFILE}"
echo ""

# shellcheck disable=SC1090
source "${VENV_PATH}/bin/activate"

kolla-ansible deploy -i "${INVENTORY}" 2>&1 | tee "${LOGFILE}"

STATUS=${PIPESTATUS[0]}

echo ""
if [[ "${STATUS}" -eq 0 ]]; then
  echo "✅ Deploy thành công! Log tại: ${LOGFILE}"
else
  echo "❌ Deploy thất bại (exit ${STATUS}). Log tại: ${LOGFILE}"
  echo ""
  echo "=== Các dòng 'fatal:' tìm thấy trong log ==="
  grep -n "fatal:" "${LOGFILE}" || echo "(không tìm thấy dòng fatal: — kiểm tra log thủ công)"
fi

echo ""
echo "Để nén log trước khi chia sẻ/upload:"
echo "  gzip ${LOGFILE}"
