class CleanTabletLoginChallengesJob < ApplicationJob
  queue_as :default

  def perform
    TabletLoginChallenge.deletable.delete_all
  end
end
