-- rust-analyzer has to match the Rust toolchain, so it is not taken from
-- Homebrew. This copy matches Rust 1.89. After upgrading Rust, run
-- `rustup component add rust-analyzer` and set cmd to { "rust-analyzer" }.
local mason = vim.fn.stdpath("data") .. "/mason/bin/rust-analyzer"

return {
	cmd = { vim.fn.executable(mason) == 1 and mason or "rust-analyzer" },
	filetypes = { "rust" },
	root_markers = { { "Cargo.lock", "rust-project.json" }, "Cargo.toml", ".git" },
}
