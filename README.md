# mom — MoonBit 版 nom 风格解析组合子库

`mom` 是 [nom](https://github.com/rust-bakery/nom) 设计思想的 MoonBit 原生移植：用一组小而通用的解析函数组合出复杂文法，而不是为每个协议或格式手写一遍词法/语法分析器。同一套组合子可直接用于字节流（`BytesView`）、文本（`StringView`）以及增量流（`PartialView[I]`），适合网络协议、文件格式、配置文件与小型 DSL 解析。

- **组合子式 API**：解析器就是 `(I) -> IResult[I, O]` 函数，可自由组合、复用。
- **三态结果**：`Ok` / `Err` / `Incomplete`，原生支持分片增量解析。
- **结构化错误**：`ParseError` 携带 `ErrorKind`、绝对位置 `position` 与说明信息。
- **多后端通用**：不依赖特定平台，测试覆盖 `wasm`、`wasm-gc`、`js`、`native`。
- **零宽保护**：`many0` 等重复组合子遇到零宽成功会安全停止，不会死循环。

> 英文版 API 文档见 [README.mbt.md](README.mbt.md)，其中的 MoonBit 代码块由 `examples/readme` 编译并测试，保证与实现同步；项目申报方向见 [plan.md](plan.md)。

## 安装与引入

模块已发布至 [mooncakes.io](https://mooncakes.io/docs/jsjzhzjznzn/mom)，在项目中拉取依赖：

```bash
moon add jsjzhzjznzn/mom
```

并在 `moon.pkg` 中声明导入：

```json
import {
  "jsjzhzjznzn/mom",
}
```

库模块入口为 `jsjzhzjznzn/mom`，当前版本 `0.1.1`，无第三方依赖；代码中使用 `@mom.*` 调用解析器与组合子。

## 快速上手

### 解析文本

```moonbit
fn word_parser() -> @mom.Parser[StringView, StringView] {
  // 匹配一个或多个小写字母，并要求输入结束
  @mom.terminated(
    @mom.take_while1(
      fn(code) { code >= 0x61 && code <= 0x7a },
      "expected a word",
    ),
    @mom.eof(),
  )
}

fn main {
  match word_parser()("hello".exact_view()) {
    @mom.Ok(word, _) => println("matched: " + word.to_owned())
    @mom.Err(err) => println(Show::to_string(err))
    @mom.Incomplete(needed) => println("need " + needed.to_string() + " more")
  }
}
```

### 解析二进制帧

```moonbit
// 1 字节类型 + 2 字节小端长度 + 对应长度的负载
fn framed_record() -> @mom.Parser[BytesView, (Int32, BytesView)] {
  @mom.pair(@mom.u8(), @mom.length_data(@mom.le_u16()))
}
```

## 组合子一览

| 分类 | 源文件 | 常用组合子 |
| --- | --- | --- |
| 原子识别 | `basic.mbt` | `tag`、`tag_value`、`take`、`rest`、`any_unit`、`satisfy`、`unit`、`one_of`、`take_while`、`take_while1`、`take_until`、`ignore` |
| 顺序组合 | `sequence.mbt` | `pair`、`tuple3`、`tuple4`、`delimited`、`preceded`、`terminated` |
| 分支与变换 | `branch.mbt` | `alt`、`alt3`、`alt_choice`、`map`、`map_res`、`flat_map`、`verify`、`opt`、`cond`、`to_std_result`、`nothing`、`peek`、`not`、`recognize`、`value` |
| 重复与折叠 | `repeat.mbt` | `many0`、`many1`、`many_m_n`、`count`、`separated_list0`、`separated_list1`、`fold_many0`、`fold_many1` |
| 二进制读取 | `binary.mbt` | `u8`、`be_u16`/`le_u16` … `be_u64`/`le_u64`、对应的有符号整数、`be_f32`/`le_f32`、`be_f64`/`le_f64`、`length_data`、`length_prefixed`、`skip`、`eof` |
| 增量解析 | `stream.mbt` | `PartialView`、`StreamParser`、`run_stream` |

`alt` 在失败时回溯到原始输入；若某分支返回 `Incomplete`，则停止尝试后续分支，因为缺失的数据可能决定该分支的归属。`ErrorKind` 包含 `Tag`、`Take`、`TakeWhile`、`Satisfy`、`OneOf`、`Many1`、`Count`、`SeparatedList`、`Length`、`Verify`、`Eof` 与 `Custom(String)`。

## 增量（流式）解析

把解析器写成 `Parser[PartialView[I], O]`，所有组合子无需修改即可使用。驱动 `StreamParser` 逐块喂入数据，未消费的尾部会被自动缓冲：

```moonbit
fn drive(
  parser : @mom.Parser[@mom.PartialView[BytesView], BytesView],
  chunks : Array[BytesView],
  empty : BytesView,
) -> Unit {
  let stream : @mom.StreamParser[BytesView, BytesView] = @mom.StreamParser::new(
    parser, empty,
  )
  let mut i = 0
  let mut settled = false
  while i < chunks.length() && !settled {
    match stream.feed(Some(chunks[i])) {
      @mom.Done(_value) => settled = true
      @mom.Need(_needed) => i = i + 1
      @mom.Failed(err) => {
        println(Show::to_string(err))
        settled = true
      }
    }
  }
  if !settled {
    // 声明流结束，让仍缺少数据的解析器给出明确错误
    match stream.feed(None, complete=true) {
      @mom.Done(_value) => ()
      @mom.Need(_needed) => ()
      @mom.Failed(err) => println(Show::to_string(err))
    }
  }
}
```

也可以直接用 `run_stream(parser, initial, chunks)` 驱动一组分块；分块耗尽时会自动声明流结束。完整可编译示例见 `examples/readme/readme.mbt`。

## 示例与命令行演示

| 目录 | 内容 |
| --- | --- |
| `examples/protocol` | 带 magic、版本、标志位、请求 ID 的二进制帧协议（`ping` / `text` / `metric`），含编码器与解码器 |
| `examples/expr` | 支持优先级、括号、一元负号和小数的算术表达式解析与求值 |
| `examples/config` | INI 风格配置文件解析：节、键值、注释、类型化值、绝对错误偏移与逐字节流式解析 |
| `examples/readme` | 文档中的代码片段，配有编译期检查与单元测试 |
| `cmd/mom` | 可运行的命令行演示程序 |

```bash
# 运行全部演示（表达式、二进制协议、配置解析）
moon run cmd/mom

# 传入表达式直接求值
moon run cmd/mom -- "1 + 2 * 3"
```

各示例包都带有 `*_wbtest.mbt` 白盒测试，可直接作为集成方式的参考。

## 目录结构

| 路径 | 说明 |
| --- | --- |
| `core.mbt` | `IResult`、`ParseError`、`ErrorKind` |
| `input.mbt` | `Input` trait 及 `BytesView` / `StringView` 实现 |
| `basic.mbt` / `sequence.mbt` / `branch.mbt` / `repeat.mbt` | 组合子实现 |
| `binary.mbt` | 大小端整数、浮点数读取与 `eof` |
| `stream.mbt` | `PartialView`、`StreamParser`、`run_stream` |
| `examples/`、`cmd/` | 示例包与命令行演示 |
| `README.mbt.md` | 英文版文档（MoonBit 可编译代码块） |
| `plan.md` | 项目申报书与设计方向 |
| `LICENSE` | MIT 许可证及 nom 归属说明 |
| `.github/workflows/stable_check.yml` | CI：格式、检查、构建与全目标测试 |

## 构建与测试

```bash
moon fmt               # 统一格式
moon check --deny-warn # 零警告检查
moon build --target all # 全后端构建
moon test --target all # 全后端测试（wasm / wasm-gc / js / native）
moon info              # 刷新 pkg.generated.mbti 接口
```

CI 在 Linux、macOS、Windows 上安装最新 MoonBit 工具链，执行 `moon check --deny-warn`、格式一致性检查、`moon build --target all`，以及 debug / release 两种模式下的 `moon test --target all`。

## 许可证

MIT，详见 [LICENSE](LICENSE)。`mom` 参考并重写了 [nom](https://github.com/rust-bakery/nom) 的设计，nom 同样采用 MIT 许可证；许可证文件末尾保留了归属说明。
