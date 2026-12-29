require "test_helper"
require "open3"

# The deploy of the Fizzy of this machine: dedalo/deploy-owner, dedalo/rollout and
# bin/fizzy-local. Every case runs the real scripts in a temporary checkout, over a
# temporary data root, with stubs of docker, tailscale and curl that log their
# arguments. No container, route or real file is touched.
class FizzyLocalTest < ActiveSupport::TestCase
  ROOT = Rails.root
  FILES = %w[ bin/fizzy-local dedalo/deploy-owner dedalo/deployed-revision dedalo/rollout docker-compose.fizzy-local.yml ]
  OLD_REVISION = "0" * 40

  setup do
    @box = Pathname(Dir.mktmpdir("fizzy-local-test"))
    @data = @box / "home/.local/share/handy/fizzy"
    @state = @box / "state"
    @checkout = @box / "checkout"
    [ @data / "storage", @state, @box / "stubs" ].each(&:mkpath)
    (@data / "storage/production.sqlite3").write "db"
    (@data / "production.env").write "SECRET_KEY_BASE=sample\n"
    write_credential "fizzy-custom", "fizzy-fireworks-api-key"
    write_credential "machine", "work-map-token"
    write_stubs
    create_checkout
    serve OLD_REVISION
  end

  teardown { @box.rmtree }

  test "without the mark the rollout advances the checkout and leaves the container alone" do
    landed = land_commit

    assert_rolls_out(/another product deploys the Fizzy of this machine/)

    assert_equal landed, head
    assert_empty calls
    assert_equal OLD_REVISION, served_revision
  end

  test "with the mark the rollout builds, backs up, restarts once and serves the landed commit" do
    mark "fizzy-custom\n"
    landed = land_commit

    assert_rolls_out(/deployed #{landed}/)

    assert_equal landed, head
    assert_equal landed, served_revision
    steps = calls.grep(/^(docker (compose|stop|start)|tar)/)
    assert_equal 4, steps.size, steps.join("\n")
    assert_match(/^docker compose --project-name handy-fizzy-local .* build fizzy$/, steps[0])
    assert_match(/^docker stop old$/, steps[1])
    assert_match(/^tar -czf .* storage$/, steps[2])
    assert_match(/^docker compose --project-name handy-fizzy-local .* up --detach$/, steps[3])
    assert_equal "yes", (@state / "served-during-build").read
    assert_equal "no", (@state / "served-during-backup").read
    assert_includes calls, "tailscale serve --bg --https=43008 http://127.0.0.1:3008"
    assert_includes calls, "tailscale serve --bg --https=48026 http://127.0.0.1:8026"

    archive = backups.sole
    assert_equal "600", archive.stat.mode.to_s(8).last(3)
    assert system("sha256sum", "--check", "--status", "#{archive}.sha256")
    assert_includes `tar -tzf #{archive}`, "storage/production.sqlite3"
  end

  test "the rollout does nothing when the landed commit is already served" do
    mark "fizzy-custom"
    serve head

    assert_rolls_out(/already serves/)

    assert_empty calls.grep(/^docker (compose|stop|start)/)
  end

  test "a landing of documents and tests alone is not deployed" do
    mark "fizzy-custom"
    served = head
    serve served

    documents = land_commit("docs/guía.md" => "text", "test/models/new_test.rb" => "test")
    assert_rolls_out(/only documents and tests changed/)
    assert_equal documents, head
    assert_equal served, served_revision
    assert_empty calls.grep(/^docker (compose|stop|start)/)

    code = land_commit("app/models/new.rb" => "code")
    assert_rolls_out(/deployed #{code}/)
  end

  test "the rollout skips the same files as the channel" do
    channel = (ROOT / "dedalo.toml").read[/^non_deployable = \[(.*?)\]/, 1].scan(/'(.*?)'/).flatten

    assert_includes (ROOT / "dedalo/rollout").read, "grep -qvE '#{channel.join("|")}'"
  end

  test "a mark that says something else stops the rollout before it moves anything" do
    [ "handy\n", "", "fizzy-custom\nhandy\n", " fizzy-custom\n" ].each do |content|
      mark content
      assert_invalid_mark_stops_everything
    end
  end

  test "an unreadable mark stops the rollout before it moves anything" do
    (@data / "deploy-owner").mkdir
    assert_invalid_mark_stops_everything
    (@data / "deploy-owner").rmdir

    (@data / "deploy-owner").make_symlink(@box / "missing")
    assert_invalid_mark_stops_everything
    (@data / "deploy-owner").unlink

    unless Process.uid.zero?
      mark "fizzy-custom\n"
      (@data / "deploy-owner").chmod 0o000
      assert_invalid_mark_stops_everything
    end
  end

  test "removing the mark stops this product from deploying" do
    mark "fizzy-custom\n"
    first = land_commit
    assert_rolls_out(/deployed #{first}/)
    (@state / "calls").delete

    (@data / "deploy-owner").delete
    second = land_commit
    assert_rolls_out(/another product deploys/)

    assert_equal second, head
    assert_equal first, served_revision
    assert_empty calls
    %w[ deploy backup ].each do |command|
      assert_refused(/there is no deploy-owner mark/, "bin/fizzy-local", command)
    end
    assert_empty calls
  end

  test "a failed backup starts the previous image again" do
    mark "fizzy-custom\n"
    land_commit
    (@state / "tar-fails").write ""

    assert_refused(/the previous image was started again/, "dedalo/rollout")

    assert_equal OLD_REVISION, served_revision
    assert (@state / "running").exist?
    assert_empty calls.grep(/ up --detach$/)
    assert_empty backups
  end

  test "a deadline during the backup starts the previous image again" do
    mark "fizzy-custom\n"
    land_commit
    (@state / "tar-hangs").write ""

    output = run_until_deadline("dedalo/rollout")

    assert_match(/the previous image was started again/, output)
    assert_equal OLD_REVISION, served_revision
    assert (@state / "running").exist?
    assert_empty backups
  end

  test "a deadline while Fizzy stops slowly starts it again after the group is killed" do
    mark "fizzy-custom\n"
    land_commit
    (@state / "stop-is-slow").write ""

    run_until_deadline("dedalo/rollout", started: "stop-started", grace: 0.2)

    Timeout.timeout(10) { sleep 0.05 until calls.include?("docker start old") && (@state / "running").exist? }
    assert_equal OLD_REVISION, served_revision
    assert_empty backups
  end

  test "a compose error after the backup starts the previous image again" do
    mark "fizzy-custom\n"
    land_commit
    (@state / "up-fails").write ""

    assert_refused(/the previous image was started again/, "dedalo/rollout")

    assert (@state / "running").exist?
    assert_equal OLD_REVISION, served_revision
    assert_empty backups
  end

  test "retries of an image that does not answer keep the backup taken before it" do
    mark "fizzy-custom\n"
    land_commit
    (@state / "http").write "502"

    assert_refused(/the new image does not answer/, "dedalo/rollout")
    2.times { assert_refused(/the new image does not answer/, "dedalo/rollout") }

    assert_equal 1, calls.grep(/^tar/).size
    assert_equal 1, backups.size
    assert_equal 2, calls.grep(/ up --detach --force-recreate$/).size
  end

  test "a failed build never stops Fizzy" do
    mark "fizzy-custom\n"
    land_commit
    (@state / "build-fails").write ""

    assert_refused(//, "dedalo/rollout")

    assert_equal OLD_REVISION, served_revision
    assert_empty calls.grep(/^docker stop/)
  end

  test "a data root without a database is refused before the build" do
    mark "fizzy-custom\n"
    land_commit
    (@data / "storage/production.sqlite3").delete

    assert_refused(/there is no instance in/, "dedalo/rollout")

    assert_empty calls.grep(/^docker (compose|stop)/)
  end

  test "a container that mounts another storage is refused before the build" do
    mark "fizzy-custom\n"
    land_commit
    (@state / "mount").write "/another/storage"

    assert_refused(%r{serves /another/storage, not}, "dedalo/rollout")

    assert_empty calls.grep(/^docker (compose|stop)/)
  end

  test "a missing or exposed credential is refused before the build and never printed" do
    mark "fizzy-custom\n"
    land_commit
    key = @box / "home/.dedalo/fizzy-custom/credentials/fizzy-fireworks-api-key"

    key.chmod 0o644
    output = assert_refused(/fizzy-fireworks-api-key is readable by others/, "dedalo/rollout")
    assert_not_includes output, "sample-value"

    key.delete
    assert_refused(/fizzy-fireworks-api-key is not installed/, "dedalo/rollout")
    assert_empty calls.grep(/^docker (compose|stop)/)
  end

  test "a container that does not report the new revision fails the deploy" do
    mark "fizzy-custom\n"
    land_commit
    (@state / "keeps-old-label").write ""

    assert_refused(/the container serves #{OLD_REVISION}, not #{head(:origin)}/, "dedalo/rollout")
  end

  test "only the commit that Dédalo tested is deployed" do
    mark "fizzy-custom\n"
    tested = land_commit
    land_commit

    assert_rolls_out(/deployed #{tested}/, "DEDALO_ROLLOUT_TARGET_ROOT" => tested)

    assert_equal tested, served_revision
  end

  test "a deploy keeps the five newest deploy backups and every manual one" do
    mark "fizzy-custom\n"
    land_commit
    (@data / "backups").mkpath
    old = (1..6).map { |day| @data / "backups/fizzy-deploy-2020010#{day}T000000Z.tar.gz" }
    manual = @data / "backups/fizzy-20200101T000000Z.tar.gz"
    [ *old, manual ].each { |file| file.write "old" }

    assert_rolls_out(/deployed/)

    assert_equal old.last(4), old.select(&:exist?)
    assert_equal 5, backups.size
    assert manual.exist?
  end

  test "a manual backup stops Fizzy, archives and starts the same container" do
    mark "fizzy-custom\n"

    output, status = run_script("bin/fizzy-local", "backup")

    assert status.success?, output
    assert_equal [ "docker stop old", "docker start old" ], calls.grep(/^docker (stop|start)/)
    assert_equal 1, @data.glob("backups/fizzy-2*.tar.gz").size
  end

  test "the instance keeps the names and ports that Handy gave it" do
    compose = YAML.load_file(ROOT / "docker-compose.fizzy-local.yml")
    fizzy, mailpit = compose["services"].values_at("fizzy", "mailpit")

    assert_equal "handy-fizzy-local", compose["name"]
    assert_equal "handy-fizzy-local:latest", fizzy["image"]
    assert_equal "${FIZZY_CUSTOM_COMMIT:?}", fizzy["labels"]["la.handy.source-commit"]
    assert_equal [ "127.0.0.1:${FIZZY_LOCAL_PORT:-3008}:80" ], fizzy["ports"]
    assert_equal [ "127.0.0.1:${FIZZY_MAILPIT_PORT:-8026}:8025" ], mailpit["ports"]
    assert_equal [ "${FIZZY_LOCAL_STORAGE:?}:/rails/storage" ], fizzy["volumes"]
  end

  private
    def assert_rolls_out(message, env = {})
      output, status = run_script("dedalo/rollout", env: env)
      assert status.success?, output
      assert_match message, output
    end

    def assert_refused(message, *command)
      output, status = run_script(*command)
      assert_not status.success?, output
      assert_match message, output
      output
    end

    def assert_invalid_mark_stops_everything
      before = head
      land_commit
      assert_refused(/mark is not valid; nothing moved and nothing was deployed/, "dedalo/rollout")
      assert_refused(/mark is not valid; nothing was touched/, "bin/fizzy-local", "deploy")
      assert_equal before, head
      assert_empty calls
    end

    def run_script(*command, env: {})
      Open3.capture2e(script_environment.merge(env), *command, chdir: @checkout.to_s, stdin_data: "")
    end

    # What Dédalo does at a deadline: SIGTERM to the group, a grace of 5 s for the
    # process it started, and SIGKILL to the whole group as soon as that one ends.
    def run_until_deadline(*command, started: "tar-started", grace: 5)
      log = @box / "deadline.log"
      pid = spawn(script_environment, *command, chdir: @checkout.to_s, in: "/dev/null", out: log.to_s, err: %i[ child out ], pgroup: true)
      Timeout.timeout(20) { sleep 0.05 until (@state / started).exist? }
      Process.kill "TERM", -pid
      waiter = Process.detach(pid)
      waiter.join(grace)
      log.read
    ensure
      begin
        Process.kill "KILL", -pid
      rescue Errno::ESRCH
        nil
      end
    end

    def script_environment
      ENV.keys.grep(/\A(FIZZY_|DEDALO_|GIT_)/).index_with { nil }.merge(git_identity).merge(
        "HOME" => (@box / "home").to_s, "STATE" => @state.to_s,
        "PATH" => "#{@box / "stubs"}:/usr/local/bin:/usr/bin:/bin"
      )
    end

    def mark(content)
      (@data / "deploy-owner").write content
    end

    # A running container named `old` that serves the real storage.
    def serve(revision)
      (@state / "container").write "old"
      (@state / "running").write ""
      (@state / "mount").write (@data / "storage").to_s
      (@state / "label").write revision
    end

    def served_revision = (@state / "label").read

    def calls
      (@state / "calls").exist? ? (@state / "calls").readlines(chomp: true) : []
    end

    def backups = @data.glob("backups/fizzy-deploy-*.tar.gz")

    def create_checkout
      git "init", "--quiet", "--bare", "--initial-branch=main", "origin.git", dir: @box
      git "clone", "--quiet", "origin.git", "checkout", dir: @box
      FILES.each do |file|
        (@checkout / file).dirname.mkpath
        FileUtils.cp ROOT / file, @checkout / file, preserve: true
      end
      git "checkout", "--quiet", "-B", "main"
      git "add", "."
      git "commit", "--quiet", "--message", "seed"
      git "push", "--quiet", "origin", "main"
    end

    # A commit on origin/main that the checkout does not have yet.
    def land_commit(files = { "app/landed.rb" => SecureRandom.hex })
      author = @box / "author"
      git "clone", "--quiet", "origin.git", "author", dir: @box unless author.exist?
      git "pull", "--quiet", "--ff-only", dir: author
      files.each do |path, content|
        (author / path).dirname.mkpath
        (author / path).write content
      end
      git "add", ".", dir: author
      git "commit", "--quiet", "--message", "landed", dir: author
      git "push", "--quiet", "origin", "HEAD:main", dir: author
      git "rev-parse", "HEAD", dir: author
    end

    def head(where = :checkout)
      where == :origin ? git("ls-remote", "origin", "refs/heads/main").split.first : git("rev-parse", "HEAD")
    end

    def git(*arguments, dir: @checkout)
      output, status = Open3.capture2e(git_identity, "git", *arguments, chdir: dir.to_s)
      assert status.success?, output
      output.strip
    end

    def git_identity
      %w[ AUTHOR COMMITTER ].flat_map { |role| [ [ "GIT_#{role}_NAME", "Test" ], [ "GIT_#{role}_EMAIL", "test@example.com" ] ] }.to_h
        .merge("GIT_CONFIG_GLOBAL" => "/dev/null", "GIT_CONFIG_SYSTEM" => "/dev/null")
    end

    def write_credential(scope, name)
      file = @box / "home/.dedalo/#{scope}/credentials/#{name}"
      file.dirname.mkpath
      file.write "sample-value\n"
      file.chmod 0o600
    end

    def write_stubs
      write_stub "docker", <<~'BASH'
        running() { [[ -f "$STATE/running" ]] && echo yes || echo no; }
        case "$*" in
          "ps --all --quiet "*) cat "$STATE/container" ;;
          "ps --quiet "*) [[ ! -f "$STATE/running" ]] || cat "$STATE/container" ;;
          *"index .Config.Labels"*) cat "$STATE/label" ;;
          *".State.Running"*) [[ -f "$STATE/running" ]] && echo true || echo false ;;
          *"range .Mounts"*) cat "$STATE/mount" ;;
          "stop "*)
            if [[ -f "$STATE/stop-is-slow" ]]; then touch "$STATE/stop-started"; /usr/bin/sleep 1; fi
            rm -f "$STATE/running" ;;
          "start "*) /usr/bin/sleep 0.3; touch "$STATE/running" ;;
          "compose "*" build fizzy")
            [[ ! -f "$STATE/build-fails" ]] || exit 1
            printf '%s' "$(running)" > "$STATE/served-during-build" ;;
          "compose "*" up --detach"*)
            [[ ! -f "$STATE/up-fails" ]] || exit 1
            printf new > "$STATE/container"
            touch "$STATE/running"
            [[ -f "$STATE/keeps-old-label" ]] || printf '%s' "$FIZZY_CUSTOM_COMMIT" > "$STATE/label" ;;
          *) echo "unexpected docker $*" >&2; exit 1 ;;
        esac
      BASH
      write_stub "tar", <<~'BASH'
        [[ -f "$STATE/running" ]] && printf yes > "$STATE/served-during-backup" || printf no > "$STATE/served-during-backup"
        if [[ -f "$STATE/tar-fails" ]]; then echo partial > "$2"; echo "No space left on device" >&2; exit 2; fi
        if [[ -f "$STATE/tar-hangs" ]]; then echo partial > "$2"; touch "$STATE/tar-started"; exec /usr/bin/sleep 30; fi
        exec /usr/bin/tar "$@"
      BASH
      write_stub "tailscale", <<~'BASH'
        [[ "$1" != status ]] || echo '{"Self":{"DNSName":"box.example.ts.net."}}'
      BASH
      write_stub "curl", %(cat "$STATE/http" 2>/dev/null || printf 200\n), log: false
      write_stub "sleep", "exit 0\n", log: false
    end

    def write_stub(name, body, log: true)
      file = @box / "stubs" / name
      file.write [ "#!/usr/bin/env bash", (%(printf '%s\\n' "#{name} $*" >> "$STATE/calls") if log), body ].compact.join("\n")
      file.chmod 0o755
    end
end
