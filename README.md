# PPAC Copilot 크레딧 사용량을 Power BI로 가져오기

Power Platform 관리 센터(PPAC)의 Copilot 크레딧 사용량을 Power BI에서 확인하는 예제입니다. 예약된 Power Automate 클라우드 플로우가 에이전트별 사용량과 환경별 청구 CSV를 SharePoint에 저장한 뒤 Power BI 시맨틱 모델의 새로 고침을 요청합니다.

## 이 예제의 목적

Power Automate Premium 라이선스 없이, 적절한 권한을 보유한 관리자가 Microsoft 365 E3(ME3), E5(ME5), E7(ME7)에 포함된 [Power Automate 사용권(Seeded)](https://learn.microsoft.com/en-us/power-platform/admin/power-automate-licensing/deep-dive-on-specific-license#power-automate-seeded-licenses)만으로 PPAC 데이터를 Power BI 시맨틱 모델에 반영하는 흐름을 구성할 수 있음을 보여줍니다. 이 플로우는 Power Platform for Admins V2, SharePoint, Power BI 표준 커넥터만 사용합니다. SharePoint Online과 Power BI에 필요한 라이선스 및 권한은 별도로 확인합니다.

## 시작하기

[설치 및 실습 가이드](./setup-guide.md)에서 SharePoint와 Power BI 시맨틱 모델 만들기, 솔루션 가져오기, 첫 실행과 샘플 보고서 확인까지 따라 할 수 있습니다.

## 운영 전 유의사항

이 솔루션은 구현 가능성을 보여주는 참고 예제입니다. 실제 운영에 적용하려면 조직의 보안 정책, 권한, 실행 일정, 데이터 보존 요건에 맞게 플로우를 조정해야 합니다. 또한 이 예제에서 사용하는 [Copilot 크레딧 사용량 보고서 API](https://learn.microsoft.com/en-us/power-platform/admin/programmability-tutorial-download-copilot-credit-usage-reports?tabs=power-automate)는 공개 미리 보기이며, Microsoft는 프로덕션 용도로 사용하지 않도록 안내합니다.
