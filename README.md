# FIFO UVM Verification

8비트 × 4-depth 동기식 FIFO를 SystemVerilog로 설계하고, UVM 테스트벤치로 검증한 개인 프로젝트입니다. 제약 조건 기반 무작위 push/pop 시퀀스 4,000회를 수행했고, Scoreboard 비교 결과 **2,016건 Pass / 0건 Fail**, 기능 커버리지 **100%**를 달성했습니다.

| 구분 | 내용 |
| --- | --- |
| 직접 설계 | FIFO RTL (`rtl/fifo.sv`) |
| 수업 코드 재사용·응용 | UVM 테스트벤치 (`tb/tb_fifo_uvm.sv`) |

> 📑 발표 자료: [Project_FIFO_UVM.pdf](docs/Project_FIFO_UVM.pdf)

## System Overview

[![UVM Architecture](docs/uvm_architecture.png)](docs/uvm_architecture.png)

### System Flow

1. **Sequence → Driver (자극 생성)** — 무작위 push/pop/wdata 트랜잭션을 만들고, Driver가 클럭 하강 에지에 DUT 핀에 인가합니다.
2. **DUT (FIFO)** — 상승 에지에 데이터를 저장하거나 꺼내며 full/empty 플래그를 갱신합니다.
3. **Monitor (관찰)** — 하강 에지 1ns 뒤 DUT의 모든 입출력을 캡처해 트랜잭션으로 만들고, 상승 에지에 Scoreboard와 Coverage로 전달합니다.
4. **Scoreboard (정답 비교)** — Queue로 만든 참조 모델에 push 데이터를 쌓고, pop이 일어날 때 꺼낸 기대값과 `rdata`를 비교해 Pass/Fail을 판정합니다.
5. **Coverage (검증 완성도)** — 제어 신호, 플래그, 8비트 데이터 전 범위(0~255), push/pop 동시 동작이 모두 발생했는지 기록합니다.

## DUT: FIFO

[![FIFO Block](docs/fifo_block.png)](docs/fifo_block.png)

| 포트 | 설명 |
| --- | --- |
| `push` / `wdata[7:0]` | 쓰기 요청 / 쓰기 데이터 |
| `pop` / `rdata[7:0]` | 읽기 요청 / 읽기 데이터 (조합 출력) |
| `full` / `empty` | FIFO 가득 참 / 비어 있음 |
| `reset` | Active-low 동기 리셋 |

- **Register File:** 4개 × 8비트 저장 공간입니다. `we = push & ~full`일 때 `waddr` 위치에 씁니다.
- **Control Unit:** `wptr`, `rptr`를 관리하고, 다음 포인터 값이 상대 포인터와 같아지는 순간 full/empty를 결정합니다.

| 입력 | 현재 상태 | 포인터 동작 | 플래그 |
| --- | --- | --- | --- |
| Push | !Full | `wptr + 1` | `wptr_next == rptr` → Full = 1 |
| Push | Full | `wptr` 유지 | Overflow 차단 |
| Pop | !Empty | `rptr + 1` | `rptr_next == wptr` → Empty = 1 |
| Pop | Empty | `rptr` 유지 | Underflow 차단 |
| Push & Pop | Full | Pop만 수행 (`rptr + 1`) | Full = 0 |
| Push & Pop | Empty | Push만 수행 (`wptr + 1`) | Empty = 0 |
| Push & Pop | Normal | `wptr + 1`, `rptr + 1` | 유지 |

## UVM 테스트벤치 구조

| 컴포넌트 | 역할 |
| --- | --- |
| `fifo_seq_item` | push, pop, wdata를 무작위로 생성하는 트랜잭션 (`push` 80%, `pop` 50% 확률) |
| `fifo_sequence` | 트랜잭션 4,000개를 순서대로 생성 |
| `fifo_driver` | Reset 해제 후 클럭 하강 에지마다 트랜잭션을 DUT에 인가 |
| `fifo_monitor` | 하강 에지 + 1ns에 신호 캡처, 상승 에지에 analysis port로 전송 |
| `fifo_agent` | Driver, Monitor, Sequencer 묶음 |
| `fifo_scoreboard` | Queue(`fifo_buffer[$]`) 참조 모델과 `rdata` 비교 |
| `fifo_coverage` | push, pop, full, empty, wdata, rdata 커버포인트 + push×pop 교차 커버리지 |
| `fifo_environment` | Agent, Scoreboard, Coverage 조립 및 포트 연결 |
| `fifo_test` | Sequence를 시작하고 전체 환경 구동 |

```systemverilog
constraint c_op { push dist {0 := 2, 1 := 8};   // full 상황을 자주 만들기 위해 push 비중을 높임
                  pop  dist {0 := 5, 1 := 5}; }
```

## 결과

[![Coverage Report](docs/coverage_report.png)](docs/coverage_report.png)

```
[COV] **** Coverage Report ****
[COV] ** Overall      = 100.0%
[COV] ** push         = 100.0%
[COV] ** pop          = 100.0%
[COV] ** full         = 100.0%
[COV] ** empty        = 100.0%
[COV] ** wdata        = 100.0%
[COV] ** rdata        = 100.0%
[COV] ** push/pop     = 100.00%
[SCB] ** pass count = 2016
[SCB] ** fail count = 0
```

| Push → Full | Pop → Empty | Push & Pop 동시 |
| --- | --- | --- |
| [![](docs/simulation/push_full.png)](docs/simulation/push_full.png) | [![](docs/simulation/pop_empty.png)](docs/simulation/pop_empty.png) | [![](docs/simulation/push_pop.png)](docs/simulation/push_pop.png) |
| `wptr_next == rptr` 시점에 full = 1 | `rptr_next == wptr` 시점에 empty = 1 | 두 포인터가 함께 증가하고 플래그 유지 |

## 트러블슈팅

### 1. rdata 커버리지가 100%에 도달하지 않음

- **현상:** 2,000회 시퀀스 실행 결과 Overall 99.9%, rdata 커버리지 99.2%에서 멈춤
- **원인:** push 비중이 높아 full 상태가 자주 발생하고, full 상태에서 들어온 push 데이터는 저장되지 않음. 그 결과 실제로 FIFO를 통과해 `rdata`로 나오는 값의 종류가 0~255 전체를 채우지 못함
- **해결:** 시퀀스 반복 횟수를 2,000회에서 4,000회로 늘려 모든 rdata 값이 샘플링되도록 함

| Before (repeat 2000) | After (repeat 4000) |
| --- | --- |
| [![](docs/troubleshooting/coverage_before.png)](docs/troubleshooting/coverage_before.png) | [![](docs/troubleshooting/coverage_after.png)](docs/troubleshooting/coverage_after.png) |

### 2. Driver와 Monitor 사이의 레이스 컨디션 방지

- **현상:** Driver가 신호를 바꾸는 시점과 Monitor가 신호를 읽는 시점이 같으면, 바뀌기 전 값과 후 값 중 무엇이 캡처될지 보장되지 않음
- **원인:** 같은 클럭 에지에서 인가와 샘플링이 동시에 일어나는 구조
- **해결:** Driver는 하강 에지에 인가하고, Monitor는 하강 에지 1ns 뒤에 캡처한 다음 상승 에지에 전송하도록 타이밍을 분리

```systemverilog
// monitor
@(negedge f_if.clk);
#1;
f_item.push  = f_if.push;
...
@(posedge f_if.clk);
send.write(f_item);
```

## 디렉터리 구조

```
FIFO_UVM_Verification/
├── rtl/
│   └── fifo.sv          # fifo top, register_file, control_unit
├── tb/
│   └── tb_fifo_uvm.sv   # interface, UVM components, top testbench
└── docs/
    ├── simulation/
    └── troubleshooting/
```

## 시뮬레이션

Synopsys VCS와 Verdi를 사용했습니다.

```bash
vcs -full64 -sverilog -ntb_opts uvm-1.2 -debug_access+all -kdb \
    rtl/fifo.sv tb/tb_fifo_uvm.sv -top tb_fifo_uvm -l comp.log
./simv +UVM_TESTNAME=fifo_test -l sim.log
verdi -ssf wave.fsdb &
```

## 결론 및 고찰

- Driver와 Monitor의 동작 시점을 분리해 레이스 컨디션 없이 DUT를 관찰할 수 있었습니다.
- Scoreboard 비교와 Coverage 측정을 함께 사용해 동작의 정확성과 검증 범위를 동시에 확인했습니다.
- 개선 방향
  - 무작위 검증 외에 연속 쓰기/연속 읽기를 강제하는 시퀀스를 추가해 코너 케이스를 직접 검증
  - 현재 Scoreboard는 `rdata`만 비교하고 `full`/`empty`는 DUT의 출력을 그대로 사용하므로, 플래그가 잘못된 시점에 켜지는 오류(예: 3개에서 full)를 놓칠 수 있음. 참조 모델(Queue)에 쌓인 개수로 기대값(4개면 full, 0개면 empty)을 계산해 플래그도 비교하도록 확장

## 개발 환경

SystemVerilog · UVM 1.2 · Synopsys VCS / Verdi
