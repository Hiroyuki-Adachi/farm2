require "test_helper"

class OrganizationPrinterTokenTest < ActiveSupport::TestCase
  setup do
    @organization = organizations(:org)
  end

  test "トークンを発行するとSHA-256だけを保存し、トークンで組織を特定できる" do
    token = @organization.issue_printer_token!

    assert_predicate @organization, :printer_token_issued?
    assert_equal Digest::SHA256.hexdigest(token), @organization.printer_token_digest
    assert_not_equal token, @organization.printer_token_digest
    assert_equal @organization, Organization.authenticate_printer_token(token)
  end

  test "再発行すると古いトークンは使えない" do
    old_token = @organization.issue_printer_token!
    new_token = @organization.issue_printer_token!

    assert_nil Organization.authenticate_printer_token(old_token)
    assert_equal @organization, Organization.authenticate_printer_token(new_token)
  end

  test "無効化するとトークンは使えない" do
    token = @organization.issue_printer_token!
    @organization.revoke_printer_token!

    assert_not @organization.printer_token_issued?
    assert_nil Organization.authenticate_printer_token(token)
  end

  test "空のトークンでは組織を特定しない" do
    assert_nil Organization.authenticate_printer_token(nil)
    assert_nil Organization.authenticate_printer_token("")
  end

  test "タイムアウトは1〜60分の整数" do
    [0, 61, 1.5].each do |minutes|
      @organization.print_job_timeout_minutes = minutes
      assert_not @organization.valid?, "#{minutes}分は無効"
    end
    [1, 60].each do |minutes|
      @organization.print_job_timeout_minutes = minutes
      assert @organization.valid?, @organization.errors.full_messages.join
    end
  end
end
