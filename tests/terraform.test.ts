import { describe, expect, it } from "vitest";
import {
  countByType,
  isLocalSource,
  parseTerraformFile,
} from "../app/catalog/terraform";

const blocks = (src: string) => parseTerraformFile(src).blocks;

describe("parseTerraformFile", () => {
  it("lists top-level resources, data sources and module calls in order", () => {
    const src = `
terraform {
  required_version = ">= 1.11"
}

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "state" {
  bucket = "x"
  tags = { a = "b" }
}

module "eks" {
  source  = "../eks"
  enabled = true
}
`;
    expect(blocks(src)).toEqual([
      { kind: "data", type: "aws_caller_identity", name: "current" },
      { kind: "resource", type: "aws_s3_bucket", name: "state" },
      { kind: "module", type: "", name: "eks", source: "../eks" },
    ]);
  });

  it("ignores nested blocks, dynamic blocks and lookalikes inside strings, comments and heredocs", () => {
    const src = `
resource "aws_iam_role" "r" {
  name = "resource \\"fake\\" \\"x\\" {"
  # resource "commented" "out" {
  // module "nope" {
  /* resource "block" "comment" { */
  assume_role_policy = <<-EOT
    resource "in_heredoc" "x" {
    }}}
  EOT
  description = "\${var.a} } { \${jsonencode({ a = "}" })}"
  dynamic "inline_policy" {
    for_each = var.p
    content {
      name = inline_policy.key
    }
  }
}
`;
    expect(blocks(src)).toEqual([
      { kind: "resource", type: "aws_iam_role", name: "r" },
    ]);
  });

  it("keeps the literal source of a module and ignores a nested `source` key", () => {
    const src = `
module "a" {
  settings = {
    source = "not-this"
  }
  source = "./modules/a"
}
`;
    expect(blocks(src)).toEqual([
      { kind: "module", type: "", name: "a", source: "./modules/a" },
    ]);
  });

  it("reads escaped template markers as literal text", () => {
    expect(blocks('module "m" {\n  source = "./x$${y}"\n}\n')[0]?.source).toBe(
      "./x${y}",
    );
  });

  it("detects a state backend only inside the terraform block", () => {
    expect(
      parseTerraformFile('terraform {\n  backend "s3" {}\n}\n').backend,
    ).toBe(true);
    expect(
      parseTerraformFile('terraform {\n  required_version = "1"\n}\n').backend,
    ).toBe(false);
    expect(
      parseTerraformFile('resource "a" "b" {\n  backend "s3" {}\n}\n').backend,
    ).toBe(false);
  });

  it("fails loudly instead of guessing", () => {
    expect(() => parseTerraformFile('resource "a" "b" {\n', "x.tf")).toThrow(
      /x\.tf: unbalanced "\{"/,
    );
    expect(() => parseTerraformFile("}\n", "x.tf")).toThrow(/unbalanced "\}"/);
    expect(() => parseTerraformFile('a = "unterminated\n')).toThrow(
      /newline in a quoted string/,
    );
    expect(() => parseTerraformFile("a = <<EOT\nnever closed\n")).toThrow(
      /unterminated heredoc EOT/,
    );
    expect(() =>
      parseTerraformFile('module "m" {\n  source = "${var.x}"\n}\n'),
    ).toThrow(/non-literal source/);
  });
});

describe("countByType", () => {
  it("counts blocks per type, most frequent first, then by name", () => {
    const b = (type: string) => ({
      kind: "resource" as const,
      type,
      name: "n",
    });
    expect(countByType([b("z"), b("a"), b("z"), b("m")])).toEqual([
      { type: "z", count: 2 },
      { type: "a", count: 1 },
      { type: "m", count: 1 },
    ]);
  });
});

describe("isLocalSource", () => {
  it("accepts only relative paths", () => {
    expect(isLocalSource("./a")).toBe(true);
    expect(isLocalSource("../a")).toBe(true);
    expect(isLocalSource("terraform-aws-modules/vpc/aws")).toBe(false);
    expect(isLocalSource("git::https://example.com/x.git")).toBe(false);
  });
});
