require "test_helper"
require "open3"

# .githooks takes the place of .git/hooks when core.hooksPath names it. The review
# gate must run in both places a checkout of this repository can live.
class GitHooksTest < ActiveSupport::TestCase
  setup do
    @box = Pathname(Dir.mktmpdir("git-hooks-test"))
    @checkout = @box / "workspace/fizzy-custom"
    @checkout.mkpath
    assert system("git", "init", "--quiet", @checkout.to_s)
    FileUtils.cp_r Rails.root / ".githooks", @checkout
  end

  teardown { @box.rmtree }

  test "a checkout of this product runs the gate that Dédalo installed" do
    write_gate @checkout / ".git/hooks/pre-push", "dedalo"
    write_gate @checkout / ".git/hooks/pre-commit", "dedalo"

    assert_equal [ 7, "dedalo origin url refs\n" ], run_hook("pre-push", "origin", "url")
    assert_equal [ 7, "dedalo refs\n" ], run_hook("pre-commit")
  end

  test "a clone in the workspace of Handy keeps the gate of that workspace" do
    write_gate @box / "workspace/bin/signoff", "signoff"
    write_gate @checkout / ".git/hooks/pre-push", "dedalo"

    assert_equal [ 7, "signoff pre-push-check fizzy-custom origin url refs\n" ], run_hook("pre-push", "origin", "url")
    assert_equal [ 7, "signoff pre-commit-check fizzy-custom refs\n" ], run_hook("pre-commit")
  end

  test "a clone without a gate can push" do
    assert_equal [ 0, "" ], run_hook("pre-push", "origin", "url")
  end

  private
    # A gate that prints its name, its arguments and its input, and refuses.
    def write_gate(path, name)
      path.dirname.mkpath
      path.write %(#!/bin/sh\necho "#{name}${*:+ $*} $(cat)"\nexit 7\n)
      path.chmod 0o755
    end

    def run_hook(name, *arguments)
      output, status = Open3.capture2e(".githooks/#{name}", *arguments, chdir: @checkout.to_s, stdin_data: "refs")
      [ status.exitstatus, output ]
    end
end
