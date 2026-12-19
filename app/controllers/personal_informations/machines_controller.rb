class PersonalInformations::MachinesController < PersonalInformationsController
  def index
    @machines = MachineResultDecorator.decorate_collection(personal_machine_results)
  end

  private

  def personal_machine_results
    MachineResult.for_personal(@worker.home, personal_work_period.display_from)
  end
end
