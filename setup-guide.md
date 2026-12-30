# PPAC Copilot 크레딧 사용량 수집 실습

**대상 버전: v1.0.0.11, 비관리형 Power Platform 솔루션**

이번 실습에서는 **PPAC에서 확인할 수 있는 Copilot 크레딧 사용량을 Power BI에서도 조회**할 수 있도록 구성해보겠습니다. Power Automate로 보고서를 내려받아 SharePoint에 저장하고, 같은 파일을 Power BI Service에서 읽습니다. 본인 테넌트에서 진행하며 Power BI Desktop이나 CLI는 사용하지 않습니다.

아래 안내와 이미지의 **빨간 번호**를 따라 진행합니다. 번호는 이미지마다 1번부터 시작합니다. 이번 실습에서 만드는 작업 영역, 모델, 쿼리 이름은 화면에 남겼으며, 계정 정보와 기존 자원의 이름은 가렸습니다.

| 제공 파일 | 용도 |
| --- | --- |
| [PPAC Copilot Credits – SharePoint 솔루션 ZIP](./PPACCopilotCreditsSharePoint_1_0_0_11_unmanaged.zip) | 압축을 풀지 않고 Power Automate에 가져옵니다. 예약 플로우, 환경 변수 정의 4개, 연결 참조 3개를 포함합니다. |
| [SharePoint Snapshot Reader](./ReadSharePointCreditSnapshots.pq) | Power BI 웹의 Power Query 편집기에 붙여 넣을 M 함수입니다. |

## 전체 순서

1. [SharePoint 사이트와 폴더 만들기](#sharepoint)
2. [Power BI 작업 영역과 초기 시맨틱 모델 만들기](#model)
3. [솔루션 가져오기 및 플로우 구성](#import)
4. [한 번 테스트 실행하고 SharePoint 파일 확인](#test)
5. [첫 스냅샷으로 같은 시맨틱 모델 구성](#queries)
6. [샘플 보고서로 데이터 검증](#verify)

```mermaid
flowchart LR
    A["Power Platform 관리 센터<br/>Copilot 크레딧 보고서 API"] -->|"리소스별 사용량 + 환경별 청구"| B["Power Automate<br/>요청 → 상태 확인 → 다운로드"]
    B -->|"플로우 결과물: CSV 2개 + 매니페스트"| C["SharePoint Online, CoE 예시<br/>Documents / PPAC-Copilot-Credits-data"]
    C -->|"날짜별 최신 완료 스냅샷 선택"| D["Power BI 시맨틱 모델<br/>사용량과 청구를 별도 테이블로 로드"]
    B -.->|"매니페스트 저장 후 새로 고침 요청"| D
```

## 사전 점검

**사용 서비스**

- Power Automate
- [Copilot 크레딧 사용량 보고서 API(미리 보기)](https://learn.microsoft.com/en-us/power-platform/admin/programmability-tutorial-download-copilot-credit-usage-reports?tabs=power-automate)
- SharePoint Online
- Power BI Service

**필요한 라이선스**

- 표준 커넥터를 사용할 수 있는 Power Automate 라이선스
- SharePoint Online이 포함된 Microsoft 365 플랜
- Power BI Pro 또는 PPU

**실습 실행자에게 필요한 권한**

- **관리자 역할:** 대상 테넌트의 **Power Platform 관리자**, **Dynamics 365 관리자**, **전역 관리자** 중 하나가 필요합니다. 이 역할이 있는 계정으로 **Admins V2**에 로그인해 PPAC 보고서를 가져옵니다.
- **실습 구성 및 실행 권한:** 대상 Dataverse 환경에서 솔루션을 가져오고 플로우를 편집, 실행할 수 있어야 합니다. 실습에 사용할 사이트, 폴더, 작업 영역, 시맨틱 모델도 만들고 설정할 수 있어야 합니다. 기존 사이트를 사용한다면 사이트를 새로 만들 권한은 필요하지 않습니다.

<a id="sharepoint"></a>
## STEP 01: SharePoint 사이트와 폴더 만들기

먼저 플로우가 내려받은 결과물을 저장할 폴더를 만듭니다.

1. [SharePoint 관리 센터의 활성 사이트](https://go.microsoft.com/fwlink/?linkid=2185220)에서 **Create → Team site**를 클릭합니다. 이번 실습에서는 사이트 이름과 URL 경로를 `CoE`로 가정합니다. 소유자와 공개 범위를 지정한 뒤 **Create site**를 클릭합니다. 사용이 승인된 팀 사이트가 이미 있다면 해당 사이트를 사용해도 됩니다.
2. `CoE` 사이트의 좌측 메뉴에서 **Documents**로 이동합니다. 아래 이미지의 ① **Create or upload → Folder**를 클릭하고 이름을 `PPAC-Copilot-Credits-data`로 입력합니다. ② 위치에 폴더가 보이면 생성된 것입니다. 화면에 따라 **New → Folder**로 표시될 수 있습니다.

   ![① 폴더 생성 메뉴 ② 생성된 결과물 저장 폴더](./assets/01-sharepoint-folder.png)

3. 아래 두 값을 기록합니다. 사이트의 홈 주소를 사용하고, `Forms/AllItems.aspx`나 **Copy link**로 받은 공유 링크는 사용하지 않습니다.

| 값 | 예시 |
| --- | --- |
| SharePoint 사이트 URL | `https://contoso.sharepoint.com/sites/CoE` |
| 플로우에 입력할 폴더 경로 | `/Shared Documents/PPAC-Copilot-Credits-data` |

**`CoE → Documents → PPAC-Copilot-Credits-data`는 플로우의 결과물이 저장되는 폴더**입니다. 실행할 때 두 개의 보고서 CSV를 저장하고, 두 파일 저장을 마친 뒤 `_manifest.json`을 추가합니다. Power BI는 같은 폴더에서 완료된 스냅샷을 읽습니다. 첫 실행 전에는 폴더가 비어 있어도 됩니다.

> **참고:** **Documents**는 화면에 보이는 라이브러리 이름이고, `/Shared Documents/`는 기본 라이브러리의 URL 경로입니다. 실제 경로가 다르면 솔루션을 가져올 때 실제 값을 사용합니다. 이 폴더에는 한 테넌트의 스냅샷만 저장합니다.

<a id="model"></a>
## STEP 02: Power BI 작업 영역과 초기 시맨틱 모델 만들기

### 2.1 작업 영역 만들기

1. [Power BI Service](https://app.powerbi.com)에 **대상 테넌트** 계정으로 로그인합니다.
2. 아래 이미지처럼 좌측 메뉴의 ① **Workspaces**를 클릭합니다. 작업 영역 패널이 열리면 하단의 ② **New workspace**를 클릭합니다.

   ![① Workspaces ② New workspace](./assets/02-new-workspace.png)

3. **Name**에 원하는 작업 영역 이름을 입력합니다. 이 가이드에서는 `copilot studio agent credit usage`를 예시로 사용합니다. 조직에서 허용한 작업 영역 유형을 선택한 뒤 **Apply**를 클릭합니다. 방금 만든 작업 영역이 열리는지 확인합니다.

   ![튜토리얼 작업 영역의 이름을 입력하고 Apply 선택](./assets/03-workspace-settings.png)

### 2.2 SharePoint 파일 목록으로 시맨틱 모델 만들기

솔루션을 가져올 때 시맨틱 모델 ID가 필요합니다. 먼저 **SharePoint에 직접 연결**해 파일 목록 쿼리를 만들겠습니다. 아직 사용량 파일은 없어도 됩니다. 플로우를 처음 실행한 뒤 같은 모델에 사용량, 청구 테이블을 추가합니다.

1. 앞에서 만든 작업 영역의 좌측 상단에서 **New item**을 클릭합니다. 오른쪽 패널이 열리면 아래 이미지의 **Semantic model**을 선택합니다.

   ![New item에서 Semantic model 선택](./assets/04-new-semantic-model.png)

2. 데이터 원본을 선택하는 화면이 열리면 아래 이미지의 **Get Data**를 클릭합니다.

   ![새 모델 화면의 Get Data 버튼](./assets/05-get-data.png)

3. 데이터 원본 목록에서 **SharePoint folder**를 선택합니다. **SharePoint Online list**가 아닙니다.

   ![Power Query에서 SharePoint folder 커넥터 선택](./assets/15-sharepoint-connector.png)

4. **Site URL**에 `https://contoso.sharepoint.com/sites/CoE`처럼 실제 사이트 주소를 입력합니다. ① **Organizational account**로 로그인하고 ② **Next**를 클릭합니다. SharePoint Online에는 일반적으로 온-프레미스 게이트웨이가 필요하지 않습니다. 개인정보 수준은 조직 정책에 맞게 설정합니다.

   ![① Organizational account ② Next](./assets/16-sharepoint-authentication.png)

5. **Preview data** 화면이 열립니다. 사이트에 파일이 아직 없다면 아래 이미지처럼 **This table is empty**가 표시됩니다. 이 상태에서도 오른쪽 아래의 **Next**를 클릭해 파일 목록을 가져옵니다.

   ![파일이 없는 SharePoint 미리 보기와 Next 버튼](./assets/05a-empty-file-list.png)

   > **중요:** 파일이 보이더라도 **Combine**은 선택하지 않습니다. 지금 필요한 것은 CSV 내용이 아니라 파일 목록입니다.

6. 왼쪽 쿼리 이름을 ① `CreditSnapshotFiles`로 변경합니다. 쿼리를 우클릭한 뒤 기본으로 켜져 있는 ② **Enable load**를 클릭해 끕니다. 이 쿼리는 나중에 다른 쿼리가 참조하므로 별도 보고 테이블로 로드할 필요는 없습니다.

   ![① CreditSnapshotFiles 쿼리 ② Enable load 설정](./assets/05b-name-file-query.png)

7. 오른쪽 아래 **Create a report** 옆의 화살표를 클릭합니다. 메뉴가 열리면 **Create a semantic model only**를 선택합니다.

   ![Create a semantic model only 선택](./assets/06a-model-only.png)

8. ① 앞에서 만든 작업 영역을 선택합니다. ② 원하는 시맨틱 모델 이름을 입력하고 ③ **Create**를 클릭합니다. 이 가이드에서는 `agent copilot credit data`를 예시로 사용합니다.

   ![① 작업 영역 선택 ② 시맨틱 모델 이름 입력 ③ Create](./assets/06-create-model.png)

9. STEP 03에서 솔루션을 가져올 때 환경 변수에 입력할 두 ID를 미리 복사해 둡니다. 모델 편집 화면의 주소에서 `groups/` 뒤의 값이 **Workspace ID**, `modeling/` 뒤의 값이 **Semantic Model ID**입니다. 모델 세부 정보 화면에서는 모델 ID가 `datasets/` 뒤에 표시됩니다. **보고서 ID**와 혼동하지 마세요.

   ```text
   https://app.powerbi.com/groups/<workspace-id>/datasets/<semantic-model-id>/details
   https://app.powerbi.com/groups/<workspace-id>/modeling/<semantic-model-id>/modelView
   ```

   ![모델 편집 화면 주소의 Workspace ID와 Semantic Model ID 위치](./assets/06b-model-ids.png)

> **참고:** SharePoint에 더미 파일을 넣지 않습니다. 매니페스트를 읽는 쿼리는 첫 플로우 실행 후에 추가합니다.

<a id="import"></a>
## STEP 03: 솔루션 가져오기 및 플로우 구성

이제 SharePoint 사이트와 시맨틱 모델을 플로우에 연결하겠습니다.

### 3.1 대상 환경으로 가져오기

1. [Power Automate](https://make.powerautomate.com)의 환경 선택기에서 **대상 환경**을 확인합니다.
2. **Solutions → Import solution → Browse**에서 [v1.0.0.11 ZIP](./PPACCopilotCreditsSharePoint_1_0_0_11_unmanaged.zip)을 선택하고 **Next**를 누릅니다.

   ![① Import solution ② Browse에서 솔루션 ZIP 선택](./assets/07-import-solution.png)

3. **Connections** 화면에서 아래 세 연결을 선택합니다. 기존 연결이 없다면 새로 만들고 로그인합니다.

   ![Power BI, SharePoint, Admins V2 연결 선택 메뉴](./assets/08-connection-references.png)

4. **Environment Variables**에서 아래 예시를 참고해 실제 값을 입력하고 **Import**를 누릅니다.

   | 환경 변수 | 입력할 값 | 입력 예시 |
   | --- | --- | --- |
   | **SharePoint Site URL**, `ppaccr_SharePointSiteUrl` | STEP 01에서 복사한 사이트 URL. 끝에 `/`를 붙이지 않습니다. | `https://contoso.sharepoint.com/sites/CoE` |
   | **SharePoint Folder Path**, `ppaccr_SharePointFolderPath` | STEP 01에서 확인한 라이브러리와 폴더의 상대 경로. 사이트 URL은 포함하지 않습니다. | `/Shared Documents/PPAC-Copilot-Credits-data` (기본값) |
   | **Power BI Workspace ID**, `ppaccr_PowerBIWorkspaceId` | STEP 02에서 복사한 작업 영역 GUID | `11111111-1111-4111-8111-111111111111` |
   | **Power BI Semantic Model ID**, `ppaccr_PowerBISemanticModelId` | STEP 02에서 복사한 시맨틱 모델 GUID | `22222222-2222-4222-8222-222222222222` |

   ![환경 변수 네 개를 입력한 뒤 Import를 선택하는 화면](./assets/09-environment-variables.png)

### 3.2 플로우 설정 확인 후 활성화

1. **Solutions → PPAC Copilot Credits - SharePoint → Cloud flows**에서 **PPAC Copilot Credits - SharePoint**를 엽니다.
2. 디자이너에서 **Scheduled trigger**의 **Parameters**를 확인합니다. 이 패키지 기본 일정은 **매일 11:05 서울 시간(UTC+9)** 입니다. 다른 시간대가 필요하면 여기에서 시간대와 시각을 수정하고, 미리 보기에 원하는 시간만 나오는지 확인합니다.

   ![① Scheduled trigger ② 시간대, 시각 및 미리 보기](./assets/11-recurrence-schedule.png)

   **왜 오전 11시 5분에 실행하나요?** PPAC에 전날 사용량이 하루 한 번 추가되는 것을 고려해 UTC+0 기준 00:00(한국 시간 오전 9시)을 기준 시각으로 잡았습니다. 실제 데이터 반영은 이보다 늦어질 수 있으므로 2시간 5분의 여유를 두고 오전 11시 5분에 수집하도록 설정했습니다.

3. 기본 수집 범위는 **실행 기준 직전 30일(UTC), 전일까지**입니다. 날짜를 바꿔 시험할 때만 병렬 **Start date**와 **End date** Compose를 수정하세요. 고정 날짜는 `yyyy-MM-dd`로 입력합니다. **Snapshot**과 뒤의 보고서 요청, 파일 이름, 매니페스트에 같은 날짜가 적용됩니다. 시험 후 정기 운영 범위로 복구하세요.
4. 변경한 경우 저장하고 **Publish**가 표시되면 게시합니다. 플로우는 패키지에서 **Off** 상태이므로, 준비가 끝난 뒤 **Turn on** 또는 **Enabled** 토글로 활성화합니다.

   ![가져온 클라우드 플로우의 Enabled 토글](./assets/10-enable-flow.png)

<a id="test"></a>
## STEP 04: 플로우 테스트 실행 및 결과물 확인

플로우를 한 번 실행해서 첫 번째 스냅샷을 만들겠습니다. 이 파일을 다음 단계에서 Power BI에 연결합니다.

1. 플로우 편집 화면에서 **Test → Manually → Test**를 누릅니다. **Run flow** 확인 창이 열리면 대상을 확인하고 실행합니다. 플로우 세부 정보에서 **Run**을 선택해도 됩니다.

   ![① Manually 선택 ② Test 실행](./assets/12-test-manually.png)

2. **Run history**에서 해당 실행을 열어 두 보고서의 저장과 **Commit manifest**가 성공했는지 확인합니다. `Submit report`의 **202 Accepted**는 생성 요청을 받았다는 뜻이며, 생성 완료는 이후 상태 조회 결과로 판단합니다.
3. SharePoint의 대상 폴더에 아래처럼 **동일한 접두사**를 가진 두 CSV와 `_manifest.json` 하나가 있는지 확인합니다. 예시의 시작일과 종료일은 UTC 기준입니다.

   ```text
   20261130_20261229_20261230020500_BillingDetailsPerEnvironment.csv
   20261130_20261229_20261230020500_FeatureDetailsPerResource.csv
   20261130_20261229_20261230020500_manifest.json
   ```

   파일명 규칙은 `시작일_종료일_요청시각_보고서이름.csv`입니다. 요청 시각은 **UTC+0 기준**이며, 24시간제 `yyyyMMddHHmmss` 형식으로 기록합니다. 플로우는 두 CSV를 저장하고 나서 매니페스트를 작성합니다. **CSV만 있고 매니페스트가 없으면 완료된 스냅샷으로 취급하지 않습니다.**

   ![SharePoint 결과물 폴더에 저장된 두 CSV와 매니페스트](./assets/13-first-snapshot.png)

> **참고:** 아직 모델에 사용량, 청구 쿼리를 추가하지 않았습니다. 첫 실행의 마지막 새로 고침 요청이 실패하더라도 **두 CSV와 매니페스트가 모두 저장됐다면** 다음 단계로 진행합니다. 실제 적재는 STEP 06에서 확인합니다.

<a id="queries"></a>
## STEP 05: 시맨틱 모델에 사용량, 청구 데이터 연결

첫 실행에서 저장한 파일을 사용해 두 보고 테이블을 추가합니다. 앞서 만든 모델을 그대로 사용합니다.

### 5.1 기존 SharePoint 파일 목록 확인

1. [Power BI Service](https://app.powerbi.com)에 접속한 뒤 STEP 02에서 만든 시맨틱 모델의 **… → Open semantic model**을 클릭합니다. 아래 이미지처럼 ① **Viewing → Editing**으로 전환한 뒤 ② **Transform data**를 클릭합니다.

   ![① Editing 모드 ② Transform data](./assets/14-edit-model.png)

2. STEP 02에서 만든 `CreditSnapshotFiles` 쿼리를 클릭합니다. **Name**, **Folder Path**, **Content** 열이 있는지 확인합니다. 첫 실행의 파일이 보이지 않으면 **Refresh preview**를 실행합니다. **Content**의 `Binary`는 CSV의 각 행이 아니라 파일 자체를 뜻합니다.
3. ① 첫 스냅샷 파일의 **Folder Path** 셀을 선택합니다. ② **Table cell details**에서 끝의 `/`와 공백을 포함한 전체 값을 복사합니다. 이 **전체 폴더 URL**은 플로우에 입력한 `/Shared Documents/...` 상대 경로와 다릅니다.

   ![① Folder Path 셀 선택 ② Table cell details에서 전체 URL 복사](./assets/17-copy-folder-path.png)

### 5.2 Snapshot Reader 추가

1. **New source → Blank query**를 선택합니다.

   ![Power Query의 Blank query 메뉴](./assets/18-add-blank-query.png)

2. ① [ReadSharePointCreditSnapshots.pq](./ReadSharePointCreditSnapshots.pq)의 전체 내용을 스크립트 편집기에 붙여 넣고 ② **Next**를 누릅니다.

   ![① Snapshot Reader 붙여 넣기 ② Next](./assets/19-paste-reader.png)

3. 쿼리 이름을 `ReadSharePointCreditSnapshots`로 지정합니다. 왼쪽에 함수 아이콘(`fx`)과 쿼리 이름이 보이면 정상입니다.

   ![생성된 ReadSharePointCreditSnapshots 함수](./assets/19a-reader-function.png)

### 5.3 사용량과 청구 쿼리 추가

각 식의 예시 URL은 5.1단계에서 복사한 실제 **Folder Path**로 교체합니다. 첫 번째 인수는 파일 목록 쿼리, 두 번째는 폴더 URL, 세 번째는 보고서 이름입니다.

1. **Blank query**를 만들고 아래 식을 붙여 넣습니다. **Next**를 누른 뒤 이름을 `AgentCreditUsage`로 지정합니다.

   ```powerquery
   ReadSharePointCreditSnapshots(
       CreditSnapshotFiles,
       "https://contoso.sharepoint.com/sites/CoE/Shared Documents/PPAC-Copilot-Credits-data/",
       "FeatureDetailsPerResource"
   )
   ```

   ![① 리소스별 사용량 쿼리 입력 ② Next](./assets/20a-usage-query.png)

2. **Blank query**를 하나 더 만들고 아래 식을 붙여 넣습니다. **Next**를 누른 뒤 이름을 `EnvironmentCreditBilling`으로 지정합니다.

   ```powerquery
   ReadSharePointCreditSnapshots(
       CreditSnapshotFiles,
       "https://contoso.sharepoint.com/sites/CoE/Shared Documents/PPAC-Copilot-Credits-data/",
       "BillingDetailsPerEnvironment"
   )
   ```

   ![왼쪽에 추가된 AgentCreditUsage 및 EnvironmentCreditBilling 쿼리](./assets/20-two-reporting-queries.png)

3. 두 쿼리의 미리 보기에는 파일 목록이 아니라 **STEP 04에서 SharePoint에 저장한 CSV 파일의 데이터**가 표시됩니다. `AgentCreditUsage`에는 `ConsumptionDate`, `ResourceID`, `BilledCredits`, `NonBilledCredits`가, `EnvironmentCreditBilling`에는 `BilledDate`, `EnvironmentID`, `CapacityPackCreditsConsumed`, `PayGoConsumedQuantity`가 있는지 확인합니다. 원본 청구 CSV에 헤더만 있으면 0행이 나올 수 있습니다.
4. **Save**를 클릭합니다.

   ![Power Query 변경을 적용하는 Save 버튼](./assets/22-save-queries.png)

> **팁:** 매 실행의 30일 CSV를 그대로 합치면 겹치는 날짜가 중복 집계됩니다. Snapshot Reader는 `_manifest.json`을 기준으로 **날짜마다 가장 최근에 완료된 스냅샷**을 사용합니다. 새 스냅샷의 범위 밖인 날짜는 이전 파일에서 읽습니다.

<a id="verify"></a>
## STEP 06: 샘플 보고서로 데이터 검증

마지막으로 앞에서 만든 시맨틱 모델로 샘플 보고서를 만들어 에이전트별 크레딧 사용량을 확인하겠습니다.

1. 작업 영역으로 돌아와 앞에서 만든 시맨틱 모델의 **… → New report**에서 ① **+ Create report**를 클릭합니다. 빈 보고서 편집 화면이 열립니다.

   ![① + Create report](./assets/21-refresh-menu.png)

2. 보고서 편집 화면의 **Visualizations**에서 ① **Table** 아이콘을 클릭합니다. **Data**에서 `AgentCreditUsage`를 펼치고 `ResourceName`, `ConsumptionDate`, `BilledCredits`, `NonBilledCredits`를 ② **Columns**에 추가합니다. 에이전트 이름이 같은 리소스를 구분하려면 `ResourceID`도 추가합니다.

   ![① Table 시각화 선택 ② Columns에 필드 추가](./assets/23-sample-report-table.png)

   이제 표에서 에이전트별 크레딧 사용량을 확인할 수 있습니다. 스크린샷의 표 데이터는 예시입니다.

### 구축 완료 및 다음 예약 실행

표에 에이전트별 크레딧 사용량이 표시되면, **PPAC 보고서 수집부터 Power BI 보고서까지 구축이 완료된 것입니다.** 원본 청구 CSV에 청구 내역이 없다면 청구 테이블은 비어 있어도 정상입니다.

```mermaid
flowchart LR
    A["Power Platform 관리 센터<br/>Copilot 크레딧 보고서 API"] -->|"리소스별 사용량 + 환경별 청구"| B["Power Automate<br/>요청 → 상태 확인 → 다운로드"]
    B -->|"CSV 2개 저장 후 매니페스트 작성"| C["SharePoint Online<br/>CoE / Documents / PPAC-Copilot-Credits-data"]
    C -->|"날짜별 최신 완료 스냅샷 선택"| D["Power BI 시맨틱 모델<br/>AgentCreditUsage, EnvironmentCreditBilling"]
    B -.->|"매니페스트 저장 후 새로 고침 요청"| D
    D --> E["Power BI 샘플 보고서<br/>Table 시각화"]
```

1. **SharePoint에 새 파일이 추가됩니다.** 다음 예약 시각이 되면(기본값: 매일 11:05 서울 시간, UTC+9) 플로우가 UTC 기준 전일까지의 30일치 보고서를 가져옵니다. 기존 파일은 그대로 두고, 같은 접두사를 가진 사용량 CSV와 청구 CSV를 새로 저장합니다. 두 파일을 모두 저장한 뒤 매니페스트를 추가합니다. 예를 들어 12월 31일의 기본 예약 실행에서는 아래와 같은 파일이 추가됩니다.

   ```text
   20261201_20261230_20261231020500_FeatureDetailsPerResource.csv
   20261201_20261230_20261231020500_BillingDetailsPerEnvironment.csv
   20261201_20261230_20261231020500_manifest.json
   ```

2. **Power BI 시맨틱 모델이 새로 고쳐집니다.** 플로우는 매니페스트를 저장한 뒤 모델 새로 고침을 요청합니다. 모델은 두 테이블을 전체 Import 새로 고침으로 다시 구성합니다. 겹치는 날짜는 더하지 않고 **해당 날짜를 포함하는 최신 완료 스냅샷**에서 읽습니다. 새 스냅샷 범위 밖의 날짜는 SharePoint에 남아 있는 이전 스냅샷에서 계속 읽습니다.

   ![30일 스냅샷을 세 번 수집하면 겹치는 날짜는 최신 스냅샷으로 바뀌고, 더 오래된 날짜는 이전 스냅샷에서 유지됩니다](./assets/24-daily-snapshot-three-runs.png)

3. **보고서에서 갱신된 값을 확인합니다.** 다음 예약 실행 후 SharePoint의 새 파일 세 개와 모델의 **Refresh history**를 각각 확인합니다. 새로 고침이 완료되면 같은 시맨틱 모델에 연결된 보고서를 열어 갱신된 값을 볼 수 있습니다.

> **참고:** 플로우가 새로 고침을 요청하므로 별도의 Power BI 예약은 필수가 아닙니다. 과거 날짜에 필요한 파일이 있을 수 있으니, 보존 계획 없이 이전 스냅샷을 삭제하지 않습니다.

> [Copilot 크레딧 사용량 보고서 API](https://learn.microsoft.com/en-us/power-platform/admin/programmability-tutorial-download-copilot-credit-usage-reports?tabs=power-automate)는 공개 미리 보기입니다. Microsoft는 프로덕션 용도로 사용하지 않도록 안내합니다.

## Microsoft 문서

- [SharePoint 사이트 만들기](https://learn.microsoft.com/en-us/sharepoint/create-site-collection)
- [Power BI 작업 영역 만들기](https://learn.microsoft.com/en-us/power-bi/collaborate-share/service-create-the-new-workspaces)
- [Power Automate 솔루션 가져오기](https://learn.microsoft.com/en-us/power-automate/import-flow-solution)
- [Copilot 크레딧 보고서 다운로드(미리 보기)](https://learn.microsoft.com/en-us/power-platform/admin/programmability-tutorial-download-copilot-credit-usage-reports?tabs=power-automate)
- [Power BI Service에서 시맨틱 모델 편집](https://learn.microsoft.com/en-us/power-bi/transform-model/service-edit-data-models)
- [Power Query SharePoint 폴더 커넥터](https://learn.microsoft.com/en-us/power-query/connectors/sharepoint-folder)
- [Power BI Service에서 클라우드 연결 설정](https://learn.microsoft.com/en-us/power-bi/connect-data/service-connect-cloud-data-sources)
