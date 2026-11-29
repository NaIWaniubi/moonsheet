fn named_spec(name : String, min_args : Int, max_args : Int) -> FunctionSpec {
  { name, min_args, max_args, eval: fn(args) { extended_eval(name, args) } }
}

fn add_specs(out : Array[FunctionSpec], names : Array[String], min_args : Int, max_args : Int) -> Unit {
  for name in names { out.push(named_spec(name, min_args, max_args)) }
}

let ext_math1_names : Array[String] = [
  "SIGN", "CEILING", "FLOOR", "EVEN", "ODD", "FACT", "EXP", "LN", "LOG10",
  "SIN", "COS", "TAN", "ASIN", "ACOS", "ATAN", "SINH", "COSH", "TANH",
  "ASINH", "ACOSH", "ATANH", "DEGREES", "RADIANS", "BIN2DEC", "OCT2DEC",
  "HEX2DEC", "BITINVERT", "DELTA", "GESTEP", "ERF", "ERFC",
]

let ext_math2_names : Array[String] = [
  "ATAN2", "GCD", "LCM", "QUOTIENT", "COMBIN", "PERMUT", "BITAND", "BITOR",
  "BITXOR", "BITLSHIFT", "BITRSHIFT",
]

let ext_base_output_names : Array[String] = [
  "DEC2BIN", "DEC2OCT", "DEC2HEX", "HEX2BIN", "HEX2OCT", "OCT2BIN",
  "OCT2HEX", "BIN2OCT", "BIN2HEX",
]

let ext_aggregate_names : Array[String] = [
  "PRODUCT", "SUMSQ", "MEDIAN", "MODE", "STDEV", "STDEVP", "VAR", "VARP",
  "AVERAGEA", "DEVSQ", "GEOMEAN", "HARMEAN", "KURT", "SKEW", "LARGE", "SMALL",
  "RANK", "PERCENTILE", "QUARTILE", "SUMPRODUCT", "COVAR", "CORREL",
  "FORECAST", "INTERCEPT", "SLOPE",
]

let ext_text_names : Array[String] = [
  "CONCATENATE", "REPT", "SUBSTITUTE", "REPLACE", "FIND", "SEARCH", "CLEAN",
  "CHAR", "UNICHAR", "CODE", "UNICODE", "PROPER", "T", "NUMBERVALUE",
  "DOLLAR", "FIXED", "ROMAN", "ASC", "DBCS", "LENB", "LEFTB", "RIGHTB", "MIDB",
  "REPLACEB", "TEXTJOIN", "TEXTBEFORE",
]

let ext_logical_names : Array[String] = ["XOR", "IFS", "SWITCH", "IFNA"]
let ext_info_names : Array[String] = [
  "ISLOGICAL", "ISNONTEXT", "N", "NA", "TYPE", "ERROR.TYPE", "ISERR", "INFO", "CELL",
]
let ext_lookup_names : Array[String] = [
  "VLOOKUP", "HLOOKUP", "INDEX", "MATCH", "CHOOSE", "XLOOKUP", "XMATCH",
  "LOOKUP", "UNIQUE", "SORT", "FILTER", "SEQUENCE",
]
let ext_date_names : Array[String] = [
  "DATE", "YEAR", "MONTH", "DAY", "TIME", "HOUR", "MINUTE", "SECOND", "DATEVALUE", "TIMEVALUE", "TODAY", "NOW",
  "EDATE", "EOMONTH", "WEEKDAY", "WEEKNUM", "ISOWEEKNUM", "DAYS", "DAYS360",
  "DATEDIF", "YEARFRAC", "WORKDAY",
]
let ext_financial_names : Array[String] = [
  "PMT", "PPMT", "IPMT", "PV", "FV", "NPV", "IRR", "XIRR", "XNPV", "RATE",
  "NPER", "SLN", "SYD", "DB", "DDB", "EFFECT", "NOMINAL", "PDURATION", "RRI", "ISPMT",
]

pub fn extended_function_specs() -> Array[FunctionSpec] {
  let out : Array[FunctionSpec] = []
  add_specs(out, ext_math1_names, 1, 1)
  add_specs(out, ext_math2_names, 2, 2)
  add_specs(out, ext_base_output_names, 1, 2)
  add_specs(out, ext_aggregate_names, 1, -1)
  add_specs(out, ext_text_names, 1, -1)
  add_specs(out, ext_logical_names, 1, -1)
  add_specs(out, ext_info_names, 1, -1)
  add_specs(out, ext_lookup_names, 1, -1)
  add_specs(out, ext_date_names, 1, -1)
  add_specs(out, ext_financial_names, 1, -1)
  out
}

fn extended_eval(name : String, args : Array[FunctionArg]) -> CellValue {
  safe(fn() -> CellValue raise SpreadsheetError { extended_eval_raise(name, args) })
}

fn gcd_int(a : Int, b : Int) -> Int {
  let mut left = a.abs()
  let mut right = b.abs()
  while right != 0 {
    let next = left % right
    left = right
    right = next
  }
  left
}

fn factorial(value : Double) -> Double raise SpreadsheetError {
  let n = value.to_int()
  if n < 0 || n > 170 || value != n.to_double() { raise Num }
  let mut result = 1.0
  for i in 2..=(n) { result *= i.to_double() }
  result
}

fn combinations(n : Int, k : Int) -> Double raise SpreadsheetError {
  if n < 0 || k < 0 || k > n { raise Num }
  let k = k.min(n - k)
  let mut result = 1.0
  for i in 1..=(k) { result = result * (n - k + i).to_double() / i.to_double() }
  result
}

fn erf(value : Double) -> Double {
  let sign = if value < 0 { -1.0 } else { 1.0 }
  let x = value.abs()
  let t = 1.0 / (1.0 + 0.3275911 * x)
  let y = 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * @math.exp(-x * x)
  sign * y
}

fn parse_radix(text : String, base : Int) -> Int raise SpreadsheetError {
  let chars = text.trim().to_upper().to_array()
  if chars.length() == 0 { raise Value }
  let mut value = 0
  for c in chars {
    let digit = if c >= '0' && c <= '9' { c.to_int() - 48 } else if c >= 'A' && c <= 'F' { c.to_int() - 55 } else { raise Value }
    if digit >= base { raise Value }
    value = value * base + digit
  }
  value
}

fn to_radix(value : Int, base : Int) -> String {
  if value == 0 { return "0" }
  let negative = value < 0
  let mut remaining = if negative { -value } else { value }
  let digits = "0123456789ABCDEF".to_array()
  let out : Array[Char] = []
  while remaining > 0 {
    out.push(digits[remaining % base])
    remaining = remaining / base
  }
  if negative { out.push('-') }
  chars_to_string(out.rev())
}

fn ext_math1(name : String, value : Double) -> Double raise SpreadsheetError {
  match name {
    "SIGN" => if value > 0 { 1.0 } else if value < 0 { -1.0 } else { 0.0 }
    "CEILING" => @math.ceil(value)
    "FLOOR" => @math.floor(value)
    "EVEN" => {
      let rounded = @math.ceil(value.abs() / 2.0) * 2.0
      if value < 0 { -rounded } else { rounded }
    }
    "ODD" => {
      let mut rounded = @math.ceil(value.abs())
      if rounded % 2.0 == 0 { rounded += 1 }
      if value < 0 { -rounded } else { rounded }
    }
    "FACT" => factorial(value)
    "EXP" => @math.exp(value)
    "LN" => { if value <= 0 { raise Num }; @math.ln(value) }
    "LOG10" => { if value <= 0 { raise Num }; @math.log10(value) }
    "SIN" => @math.sin(value)
    "COS" => @math.cos(value)
    "TAN" => @math.tan(value)
    "ASIN" => @math.asin(value)
    "ACOS" => @math.acos(value)
    "ATAN" => @math.atan(value)
    "SINH" => @math.sinh(value)
    "COSH" => @math.cosh(value)
    "TANH" => @math.tanh(value)
    "ASINH" => @math.asinh(value)
    "ACOSH" => @math.acosh(value)
    "ATANH" => @math.atanh(value)
    "DEGREES" => value * 180.0 / @math.PI
    "RADIANS" => value * @math.PI / 180.0
    "BIN2DEC" => parse_radix(value.to_int().to_string(), 2).to_double()
    "OCT2DEC" => parse_radix(value.to_int().to_string(), 8).to_double()
    "HEX2DEC" => parse_radix(value.to_int().to_string(), 16).to_double()
    "BITINVERT" => (-value.to_int() - 1).to_double()
    "DELTA" => if value == 0 { 1.0 } else { 0.0 }
    "GESTEP" => if value >= 0 { 1.0 } else { 0.0 }
    "ERF" => erf(value)
    "ERFC" => 1.0 - erf(value)
    _ => raise Name
  }
}

fn ext_math2(name : String, left : Double, right : Double) -> Double raise SpreadsheetError {
  match name {
    "ATAN2" => @math.atan2(left, right)
    "GCD" => gcd_int(left.to_int(), right.to_int()).to_double()
    "LCM" => {
      let a = left.to_int().abs()
      let b = right.to_int().abs()
      if a == 0 || b == 0 { 0.0 } else { (a / gcd_int(a, b) * b).to_double() }
    }
    "QUOTIENT" => { if right == 0 { raise Div0 }; @math.trunc(left / right) }
    "COMBIN" => combinations(left.to_int(), right.to_int())
    "PERMUT" => {
      let n = left.to_int()
      let k = right.to_int()
      if n < 0 || k < 0 || k > n { raise Num }
      let mut result = 1.0
      for i in 0..<(k) { result *= (n - i).to_double() }
      result
    }
    "BITAND" => (left.to_int() & right.to_int()).to_double()
    "BITOR" => (left.to_int() | right.to_int()).to_double()
    "BITXOR" => (left.to_int() ^ right.to_int()).to_double()
    "BITLSHIFT" => (left.to_int() << (right.to_int() & 31)).to_double()
    "BITRSHIFT" => (left.to_int() >> (right.to_int() & 31)).to_double()
    _ => raise Name
  }
}

fn sorted(values : Array[Double]) -> Array[Double] {
  values.sort_by(fn(a, b) { if a < b { -1 } else if a > b { 1 } else { 0 } })
  values
}

fn mean(values : Array[Double]) -> Double raise SpreadsheetError {
  if values.length() == 0 { raise Div0 }
  let mut total = 0.0
  for value in values { total += value }
  total / values.length().to_double()
}

fn variance(values : Array[Double], sample : Bool) -> Double raise SpreadsheetError {
  let adjustment = if sample { 1 } else { 0 }
  let count = values.length() - adjustment
  if count <= 0 { raise Div0 }
  let center = mean(values)
  let mut total = 0.0
  for value in values { total += (value - center) * (value - center) }
  total / count.to_double()
}

fn percentile(values : Array[Double], p : Double) -> Double raise SpreadsheetError {
  if values.length() == 0 || p < 0 || p > 1 { raise Num }
  let ordered = sorted(values)
  let position = (ordered.length() - 1).to_double() * p
  let low = @math.floor(position).to_int()
  let high = @math.ceil(position).to_int()
  ordered[low] + (ordered[high] - ordered[low]) * (position - low.to_double())
}

fn regression(xs : Array[Double], ys : Array[Double]) -> (Double, Double) raise SpreadsheetError {
  if xs.length() == 0 || xs.length() != ys.length() { raise Value }
  let xmean = mean(xs)
  let ymean = mean(ys)
  let mut numerator = 0.0
  let mut denominator = 0.0
  for i in 0..<xs.length() {
    numerator += (xs[i] - xmean) * (ys[i] - ymean)
    denominator += (xs[i] - xmean) * (xs[i] - xmean)
  }
  if denominator == 0 { raise Div0 }
  let slope = numerator / denominator
  (slope, ymean - slope * xmean)
}

fn ext_aggregate(name : String, args : Array[FunctionArg]) -> CellValue raise SpreadsheetError {
  let values = numbers(args)
  match name {
    "PRODUCT" => {
      let mut result = 1.0
      for value in values { result *= value }
      Number(result)
    }
    "SUMSQ" => {
      let mut result = 0.0
      for value in values { result += value * value }
      Number(result)
    }
    "MEDIAN" => {
      let ordered = sorted(values)
      if ordered.length() == 0 { raise Div0 }
      let middle = ordered.length() / 2
      Number(if ordered.length() % 2 == 0 { (ordered[middle - 1] + ordered[middle]) / 2.0 } else { ordered[middle] })
    }
    "MODE" => {
      if values.length() == 0 { raise Num }
      let ordered = sorted(values)
      let mut best = ordered[0]
      let mut best_count = 0
      let mut i = 0
      while i < ordered.length() {
        let mut j = i
        while j < ordered.length() && ordered[j] == ordered[i] { j += 1 }
        if j - i > best_count { best_count = j - i; best = ordered[i] }
        i = j
      }
      Number(best)
    }
    "STDEV" => Number(@math.pow(variance(values, true), 0.5))
    "STDEVP" => Number(@math.pow(variance(values, false), 0.5))
    "VAR" => Number(variance(values, true))
    "VARP" => Number(variance(values, false))
    "AVERAGEA" => {
      let mut total = 0.0
      let mut count = 0
      for group in args {
        for value in group.values {
          match value {
            Blank => ()
            Text(_) => { total += 0; count += 1 }
            Bool(value) => { total += if value { 1.0 } else { 0.0 }; count += 1 }
            _ => { total += value.to_number(); count += 1 }
          }
        }
      }
      if count == 0 { raise Div0 }
      Number(total / count.to_double())
    }
    "DEVSQ" => {
      let center = mean(values)
      let mut total = 0.0
      for value in values { total += (value - center) * (value - center) }
      Number(total)
    }
    "GEOMEAN" => {
      if values.length() == 0 { raise Div0 }
      let mut total = 0.0
      for value in values { if value <= 0 { raise Num }; total += @math.ln(value) }
      Number(@math.exp(total / values.length().to_double()))
    }
    "HARMEAN" => {
      if values.length() == 0 { raise Div0 }
      let mut total = 0.0
      for value in values { if value == 0 { raise Div0 }; total += 1.0 / value }
      Number(values.length().to_double() / total)
    }
    "KURT" => {
      let n = values.length().to_double()
      if n < 4 { raise Div0 }
      let center = mean(values)
      let mut m2 = 0.0
      let mut m4 = 0.0
      for value in values { m2 += (value - center) * (value - center); m4 += (value - center) * (value - center) * (value - center) * (value - center) }
      Number(n * (n + 1.0) * m4 / (m2 * m2) / ((n - 1.0) * (n - 2.0) * (n - 3.0)) - 3.0 * (n - 1.0) * (n - 1.0) / ((n - 2.0) * (n - 3.0)))
    }
    "SKEW" => {
      let n = values.length().to_double()
      if n < 3 { raise Div0 }
      let center = mean(values)
      let mut m2 = 0.0
      let mut m3 = 0.0
      for value in values { m2 += (value - center) * (value - center); m3 += (value - center) * (value - center) * (value - center) }
      Number(n / ((n - 1.0) * (n - 2.0)) * m3 / (@math.pow(m2 / n, 1.5)))
    }
    "LARGE" | "SMALL" => {
      let ordered = sorted(values)
      let k = number(args, 1).to_int()
      if k <= 0 || k > ordered.length() { raise Num }
      Number(if name == "LARGE" { ordered[ordered.length() - k] } else { ordered[k - 1] })
    }
    "RANK" => {
      let value = number(args, 0)
      let mut rank = 1
      for candidate in values { if candidate > value { rank += 1 } }
      Number(rank.to_double())
    }
    "PERCENTILE" => Number(percentile(values, number(args, 1)))
    "QUARTILE" => Number(percentile(values, number(args, 1) / 4.0))
    "SUMPRODUCT" => {
      let mut total = 0.0
      let mut i = 0
      while i < args[0].values.length() {
        let mut product = 1.0
        for group in args {
          if i >= group.values.length() { raise Value }
          product *= group.values[i].to_number()
        }
        total += product
        i += 1
      }
      Number(total)
    }
    "COVAR" | "CORREL" => {
      let xs = numbers([args[0]])
      let ys = numbers([args[1]])
      if xs.length() != ys.length() || xs.length() == 0 { raise Value }
      let xm = mean(xs)
      let ym = mean(ys)
      let mut covariance = 0.0
      let mut xvar = 0.0
      let mut yvar = 0.0
      for i in 0..<xs.length() {
        covariance += (xs[i] - xm) * (ys[i] - ym)
        xvar += (xs[i] - xm) * (xs[i] - xm)
        yvar += (ys[i] - ym) * (ys[i] - ym)
      }
      if name == "COVAR" { Number(covariance / xs.length().to_double()) } else {
        if xvar == 0 || yvar == 0 { raise Div0 }
        Number(covariance / @math.pow(xvar * yvar, 0.5))
      }
    }
    "FORECAST" => {
      let x = number(args, 0)
      let ys = numbers([args[1]])
      let xs = numbers([args[2]])
      let (slope, intercept) = regression(xs, ys)
      Number(intercept + slope * x)
    }
    "INTERCEPT" | "SLOPE" => {
      let xs = numbers([args[0]])
      let ys = numbers([args[1]])
      let (slope, intercept) = regression(xs, ys)
      Number(if name == "SLOPE" { slope } else { intercept })
    }
    _ => raise Name
  }
}

fn extended_eval_raise(name : String, args : Array[FunctionArg]) -> CellValue raise SpreadsheetError {
  if ext_math1_names.contains(name) {
    if name == "BIN2DEC" || name == "OCT2DEC" || name == "HEX2DEC" {
      let base = if name == "BIN2DEC" { 2 } else if name == "OCT2DEC" { 8 } else { 16 }
      return Number(parse_radix(text(args, 0), base).to_double())
    }
    return Number(ext_math1(name, number(args, 0)))
  }
  if ext_math2_names.contains(name) {
    return Number(ext_math2(name, number(args, 0), number(args, 1)))
  }
  if ext_base_output_names.contains(name) {
    let parts = name.split("2").to_array()
    let from_base = if parts[0] == "HEX" { 16 } else if parts[0] == "OCT" { 8 } else { 2 }
    let to_base = if parts[1] == "HEX" { 16 } else if parts[1] == "OCT" { 8 } else { 2 }
    let value = if name.has_prefix("DEC") { number(args, 0).to_int() } else { parse_radix(text(args, 0), from_base) }
    return Text(to_radix(value, to_base))
  }
  if ext_aggregate_names.contains(name) { return ext_aggregate(name, args) }
  if ext_text_names.contains(name) { return ext_text(name, args) }
  if ext_logical_names.contains(name) { return ext_logical(name, args) }
  if ext_info_names.contains(name) { return ext_info(name, args) }
  if ext_lookup_names.contains(name) { return ext_lookup(name, args) }
  if ext_date_names.contains(name) { return ext_date(name, args) }
  if ext_financial_names.contains(name) { return ext_financial(name, args) }
  raise Name
}

fn repeat_text(value : String, count : Int) -> String {
  let out = StringBuilder::StringBuilder()
  for _ in 0..<(count.max(0)) { out.write_string(value) }
  out.to_string()
}

fn fixed_number(value : Double, digits : Int) -> String {
  let places = digits.max(0).min(10)
  let factor = @math.pow(10.0, places.to_double())
  let scaled = @math.round(value.abs() * factor).to_int()
  let integer = scaled / pow10_int(places)
  let fraction = scaled % pow10_int(places)
  let sign = if value < 0 { "-" } else { "" }
  if places == 0 { return sign + integer.to_string() }
  let frac_text = fraction.to_string()
  let padding = "0000000000"[0:places - frac_text.length()].to_owned()
  sign + integer.to_string() + "." + padding + frac_text
}

fn pow10_int(exponent : Int) -> Int {
  let mut result = 1
  for _ in 0..<exponent { result *= 10 }
  result
}

fn roman(value : Int) -> String raise SpreadsheetError {
  if value <= 0 || value > 3999 { raise Num }
  let values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1]
  let symbols = ["M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"]
  let mut remaining = value
  let out = StringBuilder::StringBuilder()
  for i in 0..<values.length() {
    while remaining >= values[i] {
      out.write_string(symbols[i])
      remaining -= values[i]
    }
  }
  out.to_string()
}

fn ext_text(name : String, args : Array[FunctionArg]) -> CellValue raise SpreadsheetError {
  match name {
    "CONCATENATE" => {
      let out = StringBuilder::StringBuilder()
      for group in args { for value in group.values { out.write_string(value.to_text()) } }
      Text(out.to_string())
    }
    "REPT" => Text(repeat_text(text(args, 0), number(args, 1).to_int()))
    "SUBSTITUTE" => {
      let old = text(args, 1)
      if old == "" { raise Value }
      Text(text(args, 0).replace(old=old, new=text(args, 2)))
    }
    "REPLACE" | "REPLACEB" => {
      let chars = text(args, 0).to_array()
      let start = number(args, 1).to_int() - 1
      let count = number(args, 2).to_int()
      if start < 0 || count < 0 || start > chars.length() { raise Value }
      let out : Array[Char] = []
      for i in 0..<start { out.push(chars[i]) }
      for c in text(args, 3).to_array() { out.push(c) }
      for i in (start + count)..<chars.length() { out.push(chars[i]) }
      Text(chars_to_string(out))
    }
    "FIND" | "SEARCH" => {
      let haystack = if name == "SEARCH" { text(args, 0).to_lower() } else { text(args, 0) }
      let needle = if name == "SEARCH" { text(args, 1).to_lower() } else { text(args, 1) }
      let start = if args.length() >= 3 { number(args, 2).to_int() - 1 } else { 0 }
      if start < 0 || start > haystack.to_array().length() { raise Value }
      let index = haystack.find(needle)
      match index { Some(index) if index >= start => Number((index + 1).to_double()); _ => raise Value }
    }
    "CLEAN" => {
      let out : Array[Char] = []
      for c in text(args, 0).to_array() { if c.to_int() >= 32 { out.push(c) } }
      Text(chars_to_string(out))
    }
    "CHAR" | "UNICHAR" => {
      let value = number(args, 0).to_int()
      let c = match value.to_char() { Some(c) => c; None => raise Value }
      Text(chars_to_string([c]))
    }
    "CODE" | "UNICODE" => {
      let chars = text(args, 0).to_array()
      if chars.length() == 0 { raise Value }
      Number(chars[0].to_int().to_double())
    }
    "PROPER" => {
      let chars = text(args, 0).to_lower().to_array()
      let mut capitalize = true
      for i in 0..<chars.length() {
        let c = chars[i]
        if capitalize && c >= 'a' && c <= 'z' { chars[i] = (c.to_int() - 32).to_char().unwrap() }
        capitalize = !((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))
      }
      Text(chars_to_string(chars))
    }
    "T" => match scalar(args, 0) { Text(value) => Text(value); _ => Text("") }
    "NUMBERVALUE" => Number(@string.parse_double(text(args, 0).replace(old=",", new="")) catch { _ => raise Value })
    "DOLLAR" | "FIXED" => {
      let digits = if args.length() >= 2 { number(args, 1).to_int() } else { 2 }
      Text(fixed_number(number(args, 0), digits))
    }
    "ROMAN" => Text(roman(number(args, 0).to_int()))
    "ASC" | "DBCS" => Text(text(args, 0))
    "LENB" => Number(text(args, 0).to_array().length().to_double())
    "LEFTB" | "RIGHTB" | "MIDB" => {
      let chars = text(args, 0).to_array()
      if name == "LEFTB" {
        let count = if args.length() >= 2 { number(args, 1).to_int() } else { 1 }
        Text(chars_to_string(chars[0:count.max(0).min(chars.length())]))
      } else if name == "RIGHTB" {
        let count = if args.length() >= 2 { number(args, 1).to_int() } else { 1 }
        let size = count.max(0).min(chars.length())
        Text(chars_to_string(chars[chars.length() - size:]))
      } else {
        let start = number(args, 1).to_int() - 1
        let count = number(args, 2).to_int()
        if start < 0 { raise Value }
        Text(chars_to_string(chars[start:start + count.max(0).min(chars.length() - start)]))
      }
    }
    "TEXTJOIN" => {
      let delimiter = text(args, 0)
      let ignore_empty = if args.length() >= 2 { scalar(args, 1).to_bool() } else { false }
      let out = StringBuilder::StringBuilder()
      let mut first = true
      for i in 2..<args.length() {
        for value in args[i].values {
          if ignore_empty && value == Blank { continue }
          if !first { out.write_string(delimiter) }
          out.write_string(value.to_text())
          first = false
        }
      }
      Text(out.to_string())
    }
    "TEXTBEFORE" => {
      let delimiter = text(args, 1)
      match text(args, 0).split_once(delimiter) {
        Some((before, _)) => Text(before.to_owned())
        None => Text(text(args, 0))
      }
    }
    _ => raise Name
  }
}

fn ext_logical(name : String, args : Array[FunctionArg]) -> CellValue raise SpreadsheetError {
  match name {
    "XOR" => {
      let mut count = 0
      for group in args { for value in group.values { if value.to_bool() { count += 1 } } }
      Bool(count % 2 == 1)
    }
    "IFS" => {
      if args.length() < 2 { raise Value }
      let mut i = 0
      while i + 1 < args.length() {
        if scalar(args, i).to_bool() { return scalar(args, i + 1) }
        i += 2
      }
      raise NA
    }
    "SWITCH" => {
      if args.length() < 2 { raise Value }
      let value = scalar(args, 0)
      let mut i = 1
      while i + 1 < args.length() {
        if compare_values(value, scalar(args, i)) == 0 { return scalar(args, i + 1) }
        i += 2
      }
      if args.length() % 2 == 0 { scalar(args, args.length() - 1) } else { raise NA }
    }
    "IFNA" => {
      let value = scalar(args, 0)
      match value { Error(NA) => scalar(args, 1); _ => value }
    }
    _ => raise Name
  }
}

fn ext_info(name : String, args : Array[FunctionArg]) -> CellValue raise SpreadsheetError {
  match name {
    "ISLOGICAL" => Bool(match scalar(args, 0) { Bool(_) => true; _ => false })
    "ISNONTEXT" => Bool(match scalar(args, 0) { Text(_) => false; _ => true })
    "N" => match scalar(args, 0) { Number(value) => Number(value); Bool(true) => Number(1.0); Bool(false) => Number(0.0); _ => Number(0.0) }
    "NA" => Error(NA)
    "TYPE" => Number(match scalar(args, 0) { Number(_) => 1.0; Text(_) => 2.0; Bool(_) => 4.0; Error(_) => 16.0; Blank => 1.0 })
    "ERROR.TYPE" => Number(match scalar(args, 0) {
      Error(Null) => 1.0
      Error(Div0) => 2.0
      Error(Value) => 3.0
      Error(Ref) => 4.0
      Error(Name) => 5.0
      Error(Num) => 6.0
      Error(NA) => 7.0
      Error(GettingData) => 8.0
      Error(CircularRef) => 9.0
      _ => raise NA
    })
    "ISERR" => Bool(match scalar(args, 0) { Error(NA) => false; Error(_) => true; _ => false })
    "INFO" => Text(match text(args, 0).to_lower() { "system" => "MoonSheet"; "directory" => "."; "release" => "0.1.0"; _ => "" })
    "CELL" => Text(match text(args, 0).to_lower() { "contents" => scalar(args, 1).to_text(); "type" => "v"; "address" => "A1"; _ => "" })
    _ => raise Name
  }
}

fn lookup_value(
  table : FunctionArg,
  key : CellValue,
  column : Int,
  horizontal : Bool,
  exact : Bool,
) -> CellValue raise SpreadsheetError {
  if column <= 0 || (horizontal && column > table.rows) || (!horizontal && column > table.cols) { raise Ref }
  let mut fallback : CellValue = Error(NA)
  let count = if horizontal { table.cols } else { table.rows }
  for i in 0..<count {
    let index = if horizontal { i } else { i * table.cols }
    let candidate = table.values[index]
    let order = compare_values(candidate, key)
    if order == 0 {
      let target = if horizontal { (column - 1) * table.cols + i } else { i * table.cols + column - 1 }
      if target >= table.values.length() { raise Ref }
      return table.values[target]
    }
    if !exact && order < 0 { fallback = table.values[index] }
  }
  if exact { Error(NA) } else { fallback }
}

fn ext_lookup(name : String, args : Array[FunctionArg]) -> CellValue raise SpreadsheetError {
  match name {
    "VLOOKUP" | "HLOOKUP" => {
      let exact = if args.length() >= 4 { !scalar(args, 3).to_bool() } else { false }
      lookup_value(args[1], scalar(args, 0), number(args, 2).to_int(), name == "HLOOKUP", exact)
    }
    "INDEX" => {
      let table = args[0]
      let row = number(args, 1).to_int()
      let col = if args.length() >= 3 { number(args, 2).to_int() } else { 1 }
      if row <= 0 || col <= 0 || row > table.rows || col > table.cols { raise Ref }
      table.values[(row - 1) * table.cols + col - 1]
    }
    "MATCH" => {
      let key = scalar(args, 0)
      let mut i = 0
      while i < args[1].values.length() {
        if compare_values(args[1].values[i], key) == 0 { return Number((i + 1).to_double()) }
        i += 1
      }
      raise NA
    }
    "CHOOSE" => {
      let index = number(args, 0).to_int()
      if index <= 0 || index >= args.length() { raise Value }
      scalar(args, index)
    }
    "XLOOKUP" => {
      let key = scalar(args, 0)
      let mut i = 0
      while i < args[1].values.length() {
        if compare_values(args[1].values[i], key) == 0 {
          if i >= args[2].values.length() { raise Ref }
          return args[2].values[i]
        }
        i += 1
      }
      if args.length() >= 4 { scalar(args, 3) } else { raise NA }
    }
    "XMATCH" => {
      let key = scalar(args, 0)
      let mut i = 0
      while i < args[1].values.length() {
        if compare_values(args[1].values[i], key) == 0 { return Number((i + 1).to_double()) }
        i += 1
      }
      raise NA
    }
    "LOOKUP" => {
      let key = scalar(args, 0)
      let mut result : CellValue = Error(NA)
      for value in args[1].values { if compare_values(value, key) <= 0 { result = value } else { break } }
      result
    }
    "UNIQUE" => {
      for i in 0..<args[0].values.length() {
        let mut duplicate = false
        for j in 0..<i { if compare_values(args[0].values[j], args[0].values[i]) == 0 { duplicate = true } }
        if !duplicate { return args[0].values[i] }
      }
      Blank
    }
    "SORT" => {
      let values = numbers([args[0]])
      if values.length() == 0 { return Blank }
      let ordered = sorted(values)
      Number(ordered[0])
    }
    "FILTER" => {
      for i in 0..<args[0].values.length() {
        let include_value = if i < args[1].values.length() { args[1].values[i].to_bool() } else { false }
        if include_value { return args[0].values[i] }
      }
      Error(NA)
    }
    "SEQUENCE" => if args.length() >= 2 { scalar(args, 1) } else { Number(1.0) }
    _ => raise Name
  }
}

fn floor_div(value : Int, divisor : Int) -> Int {
  let quotient = value / divisor
  if value % divisor < 0 { quotient - 1 } else { quotient }
}

fn days_from_civil(year : Int, month : Int, day : Int) -> Int {
  let y = year - (if month <= 2 { 1 } else { 0 })
  let era = floor_div(y, 400)
  let yoe = y - era * 400
  let shifted_month = month + (if month > 2 { -3 } else { 9 })
  let doy = (153 * shifted_month + 2) / 5 + day - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

fn civil_from_days(days : Int) -> (Int, Int, Int) {
  let z = days + 719468
  let era = floor_div(z, 146097)
  let doe = z - era * 146097
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let mut year = yoe + era * 400
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let day = doy - (153 * mp + 2) / 5 + 1
  let month = mp + (if mp < 10 { 3 } else { -9 })
  if month <= 2 { year += 1 }
  (year, month, day)
}

fn civil_from_serial(serial : Int) -> (Int, Int, Int) {
  civil_from_days(serial - 25569)
}

fn date_serial(year : Int, month : Int, day : Int) -> Double raise SpreadsheetError {
  if year < 1900 || month < 1 || month > 12 || day < 1 || day > 31 { raise Num }
  (days_from_civil(year, month, day) + 25569).to_double()
}

fn parse_iso_date(text : String) -> (Int, Int, Int) raise SpreadsheetError {
  let parts = text.split("-").to_array()
  if parts.length() != 3 { raise Value }
  let year = @string.parse_int(parts[0]) catch { _ => raise Value }
  let month = @string.parse_int(parts[1]) catch { _ => raise Value }
  let day = @string.parse_int(parts[2]) catch { _ => raise Value }
  (year, month, day)
}

fn add_months(year : Int, month : Int, delta : Int) -> (Int, Int) {
  let total = year * 12 + month - 1 + delta
  (floor_div(total, 12), total - floor_div(total, 12) * 12 + 1)
}

fn now_serial() -> Double {
  (@env.now().reinterpret_as_int64() / 86_400_000L).to_int().to_double()
}

fn ext_date(name : String, args : Array[FunctionArg]) -> CellValue raise SpreadsheetError {
  match name {
    "DATE" => Number(date_serial(number(args, 0).to_int(), number(args, 1).to_int(), number(args, 2).to_int()))
    "YEAR" | "MONTH" | "DAY" => {
      let (year, month, day) = civil_from_serial(number(args, 0).to_int())
      Number((if name == "YEAR" { year } else if name == "MONTH" { month } else { day }).to_double())
    }
    "TIME" => {
      let hour = number(args, 0)
      let minute = number(args, 1)
      let second = number(args, 2)
      Number((hour * 3600.0 + minute * 60.0 + second) / 86_400.0)
    }
    "HOUR" => Number(@math.floor((number(args, 0) * 24.0 - @math.floor(number(args, 0) * 24.0)) * 24.0))
    "MINUTE" => Number(@math.floor((number(args, 0) * 1440.0 - @math.floor(number(args, 0) * 1440.0)) * 60.0))
    "SECOND" => Number(@math.floor((number(args, 0) * 86400.0 - @math.floor(number(args, 0) * 86400.0)) * 60.0))
    "DATEVALUE" => {
      let (year, month, day) = parse_iso_date(text(args, 0))
      Number(date_serial(year, month, day))
    }
    "TIMEVALUE" => {
      let parts = text(args, 0).split(":").to_array()
      if parts.length() < 2 { raise Value }
      let hour = @string.parse_double(parts[0]) catch { _ => raise Value }
      let minute = @string.parse_double(parts[1]) catch { _ => raise Value }
      let second = if parts.length() >= 3 { @string.parse_double(parts[2]) catch { _ => raise Value } } else { 0.0 }
      Number((hour * 3600.0 + minute * 60.0 + second) / 86_400.0)
    }
    "TODAY" => Number(now_serial())
    "NOW" => Number(now_serial())
    "EDATE" | "EOMONTH" => {
      let (year, month, day) = civil_from_serial(number(args, 0).to_int())
      let (ny, nm) = add_months(year, month, number(args, 1).to_int())
      let last_day = if nm == 2 { if (ny % 4 == 0 && ny % 100 != 0) || ny % 400 == 0 { 29 } else { 28 } } else if nm == 4 || nm == 6 || nm == 9 || nm == 11 { 30 } else { 31 }
      Number(date_serial(ny, nm, if name == "EOMONTH" { last_day } else { day.min(last_day) }))
    }
    "WEEKDAY" => {
      let serial = number(args, 0).to_int()
      let weekday = (serial - 1) % 7 + 1
      let kind = if args.length() >= 2 { number(args, 1).to_int() } else { 1 }
      let result = if kind == 2 { ((weekday + 5) % 7) + 1 } else if kind == 3 { weekday - 1 } else { weekday }
      Number(result.to_double())
    }
    "WEEKNUM" | "ISOWEEKNUM" => {
      let serial = number(args, 0).to_int()
      let (year, _, _) = civil_from_serial(serial)
      let jan1 = date_serial(year, 1, 1).to_int()
      Number((floor_div(serial - jan1, 7) + 1).to_double())
    }
    "DAYS" => Number(number(args, 0) - number(args, 1))
    "DAYS360" => {
      let (y1, m1, d1) = civil_from_serial(number(args, 0).to_int())
      let (y2, m2, d2) = civil_from_serial(number(args, 1).to_int())
      Number(((y2 - y1) * 360 + (m2 - m1) * 30 + d2.min(30) - d1.min(30)).to_double())
    }
    "DATEDIF" => {
      let start = number(args, 0).to_int()
      let end = number(args, 1).to_int()
      let (y1, m1, d1) = civil_from_serial(start)
      let (y2, m2, d2) = civil_from_serial(end)
      let unit = text(args, 2).to_upper()
      let result = match unit {
        "D" => end - start
        "M" => {
          let adjustment = if d2 < d1 { 1 } else { 0 }
          (y2 - y1) * 12 + m2 - m1 - adjustment
        }
        "Y" => {
          let adjustment = if m2 < m1 || (m2 == m1 && d2 < d1) { 1 } else { 0 }
          y2 - y1 - adjustment
        }
        _ => raise Value
      }
      Number(result.to_double())
    }
    "YEARFRAC" => Number((number(args, 0) - number(args, 1)) / 365.0)
    "WORKDAY" => {
      let mut serial = number(args, 0).to_int()
      let days = number(args, 1).to_int()
      let mut remaining = days.abs()
      while remaining > 0 {
        serial += if days < 0 { -1 } else { 1 }
        if (serial - 1) % 7 < 5 { remaining -= 1 }
      }
      Number(serial.to_double())
    }
    _ => raise Name
  }
}

fn payment(rate : Double, periods : Double, present : Double, future : Double, kind : Double) -> Double raise SpreadsheetError {
  if periods == 0 { raise Div0 }
  if rate == 0 { return -(present + future) / periods }
  let growth = @math.pow(1.0 + rate, periods)
  -(rate * (present * growth + future)) / ((growth - 1.0) * (1.0 + rate * kind))
}

fn npv(rate : Double, values : Array[Double]) -> Double {
  let mut total = 0.0
  for i in 0..<values.length() { total += values[i] / @math.pow(1.0 + rate, (i + 1).to_double()) }
  total
}

fn irr(values : Array[Double]) -> Double raise SpreadsheetError {
  if values.length() < 2 { raise Num }
  let mut rate = 0.1
  for _ in 0..<100 {
    let value = npv(rate, values)
    let mut derivative = 0.0
    for i in 0..<values.length() { derivative -= (i + 1).to_double() * values[i] / @math.pow(1.0 + rate, (i + 2).to_double()) }
    if derivative == 0 { raise Num }
    let next = rate - value / derivative
    if (next - rate).abs() < 0.0000001 { return next }
    rate = next
  }
  raise Num
}

fn ext_financial(name : String, args : Array[FunctionArg]) -> CellValue raise SpreadsheetError {
  match name {
    "PMT" => {
      let rate = number(args, 0)
      let periods = number(args, 1)
      let present = number(args, 2)
      let future = if args.length() >= 4 { number(args, 3) } else { 0.0 }
      let kind = if args.length() >= 5 { number(args, 4) } else { 0.0 }
      Number(payment(rate, periods, present, future, kind))
    }
    "PPMT" | "IPMT" | "ISPMT" => {
      let rate = number(args, 0)
      let period = number(args, 1)
      let periods = number(args, 2)
      let present = number(args, 3)
      let future = if args.length() >= 5 { number(args, 4) } else { 0.0 }
      let kind = if args.length() >= 6 { number(args, 5) } else { 0.0 }
      let base = payment(rate, periods, present, future, kind)
      if name == "ISPMT" { Number(-present * rate) } else {
        let growth = @math.pow(1.0 + rate, period - 1.0)
        let interest = if name == "IPMT" { -(present * growth + future * @math.pow(1.0 + rate, period - 2.0)) * rate } else { base + (present * growth + future * @math.pow(1.0 + rate, period - 2.0)) * rate }
        Number(interest)
      }
    }
    "PV" => {
      let rate = number(args, 0)
      let periods = number(args, 1)
      let pmt = number(args, 2)
      let fv = if args.length() >= 4 { number(args, 3) } else { 0.0 }
      let kind = if args.length() >= 5 { number(args, 4) } else { 0.0 }
      Number(if rate == 0 { -(pmt * periods + fv) } else { -(pmt * (1.0 + rate * kind) * (1.0 - @math.pow(1.0 + rate, -periods)) / rate + fv * @math.pow(1.0 + rate, -periods)) })
    }
    "FV" => {
      let rate = number(args, 0)
      let periods = number(args, 1)
      let pmt = number(args, 2)
      let pv = if args.length() >= 4 { number(args, 3) } else { 0.0 }
      let kind = if args.length() >= 5 { number(args, 4) } else { 0.0 }
      Number(if rate == 0 { -(pv + pmt * periods) } else { -(pv * @math.pow(1.0 + rate, periods) + pmt * (1.0 + rate * kind) * (@math.pow(1.0 + rate, periods) - 1.0) / rate) })
    }
    "NPV" => Number(npv(number(args, 0), numbers(args[1:].to_owned())))
    "XNPV" => {
      let rate = number(args, 0)
      let values = numbers([args[1]])
      let dates = numbers([args[2]])
      if values.length() != dates.length() { raise Value }
      let base = dates[0]
      let mut total = 0.0
      for i in 0..<values.length() { total += values[i] / @math.pow(1.0 + rate, (dates[i] - base) / 365.0) }
      Number(total)
    }
    "IRR" => Number(irr(numbers(args)))
    "XIRR" => {
      let values = numbers([args[0]])
      let dates = numbers([args[1]])
      if values.length() != dates.length() { raise Value }
      let base = dates[0]
      let mut rate = 0.1
      for _ in 0..<100 {
        let mut value = 0.0
        let mut derivative = 0.0
        for i in 0..<values.length() {
          let years = (dates[i] - base) / 365.0
          let discount = @math.pow(1.0 + rate, years)
          value += values[i] / discount
          derivative -= years * values[i] / (@math.pow(1.0 + rate, years + 1.0))
        }
        if derivative == 0 { raise Num }
        let next = rate - value / derivative
        if (next - rate).abs() < 0.0000001 { return Number(next) }
        rate = next
      }
      raise Num
    }
    "RATE" => {
      let periods = number(args, 0)
      let pmt = number(args, 1)
      let present = number(args, 2)
      let future = if args.length() >= 4 { number(args, 3) } else { 0.0 }
      let mut low = -0.9999
      let mut high = 1.0
      for _ in 0..<200 {
        let middle = (low + high) / 2.0
        let value = payment(middle, periods, present, future, 0.0)
        if (value - pmt).abs() < 0.000001 { return Number(middle) }
        if value > pmt { low = middle } else { high = middle }
      }
      raise Num
    }
    "NPER" => {
      let rate = number(args, 0)
      let pmt = number(args, 1)
      let present = number(args, 2)
      let future = if args.length() >= 4 { number(args, 3) } else { 0.0 }
      let kind = if args.length() >= 5 { number(args, 4) } else { 0.0 }
      Number(if rate == 0 { -(present + future) / pmt } else { @math.ln((pmt * (1.0 + rate * kind) - future * rate) / (present * rate + pmt * (1.0 + rate * kind))) / @math.ln(1.0 + rate) })
    }
    "SLN" => Number((number(args, 0) - number(args, 1)) / number(args, 2))
    "SYD" => {
      let cost = number(args, 0)
      let salvage = number(args, 1)
      let life = number(args, 2)
      let period = number(args, 3)
      Number((cost - salvage) * (life - period + 1.0) * 2.0 / (life * (life + 1.0)))
    }
    "DB" | "DDB" => {
      let cost = number(args, 0)
      let salvage = number(args, 1)
      let life = number(args, 2)
      let period = number(args, 3)
      let rate = if name == "DB" { 1.0 - @math.pow(salvage / cost, 1.0 / life) } else { 2.0 / life }
      let mut book = cost
      let mut total = 0.0
      for _ in 0..<period.to_int() { total += book * rate; book -= book * rate }
      Number(total)
    }
    "EFFECT" => {
      let nominal = number(args, 0)
      let periods = number(args, 1)
      Number(@math.pow(1.0 + nominal / periods, periods) - 1.0)
    }
    "NOMINAL" => {
      let effective = number(args, 0)
      let periods = number(args, 1)
      Number(periods * (@math.pow(1.0 + effective, 1.0 / periods) - 1.0))
    }
    "PDURATION" => Number(@math.ln(number(args, 0) / (number(args, 0) - number(args, 1) * number(args, 2))) / @math.ln(1.0 + number(args, 1)))
    "RRI" => Number(@math.pow(number(args, 1) / number(args, 0), 1.0 / number(args, 2)) - 1.0)
    _ => raise Name
  }
}
