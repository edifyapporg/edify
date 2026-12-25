require "rails_helper"

RSpec.describe ImporterJob, type: :job do
  subject { described_class.new }

  let(:import_job) { import_jobs(:import_job_7) }

  it "enqueues the job" do
    expect { described_class.perform_later(import_job: import_job) }.to have_enqueued_job(described_class)
  end

  describe "#perform" do
    let(:perform_job) { subject.perform(import_job: import_job) }

    before { allow(::Edify::Etl::ImportManager).to receive(:perform!) }

    it "sends a message to Edify::Etl::ImportManager for each unit" do
      expect(::Edify::Etl::ImportManager).to receive(:perform!).with(import_job)
      perform_job
    end

    context "when another import is to follow" do
      let(:individuals_job) { ImportJob.create!(unit: units(:sunny_hills), kind: :individuals, status: :waiting) }
      let(:households_job) { ImportJob.create!(unit: units(:sunny_hills), kind: :households, status: :waiting) }
      let(:perform_job) { subject.perform(import_job: individuals_job, next_import_job_id: households_job.id) }

      it "runs the next import once the first has finished" do
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job) do
          individuals_job.update!(status: :finished, succeeded_count: 200)
        end

        perform_job

        expect(::Edify::Etl::ImportManager).to have_received(:perform!).with(individuals_job).ordered
        expect(::Edify::Etl::ImportManager).to have_received(:perform!).with(households_job).ordered
      end

      it "runs the next import when the first fails on some rows but saves others" do
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job) do
          individuals_job.update!(status: :failed, succeeded_count: 199, failed_count: 1)
        end

        perform_job

        expect(::Edify::Etl::ImportManager).to have_received(:perform!).with(households_job)
      end

      it "fails the next import without running it when the first saves no one" do
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job) do
          individuals_job.update!(status: :failed, succeeded_count: 0)
        end

        perform_job

        expect(::Edify::Etl::ImportManager).not_to have_received(:perform!).with(households_job)
        expect(households_job.reload).to be_failed
        expect(households_job.parsed_errors).to eq([described_class::NOT_RUN_MESSAGE])
      end

      it "fails the next import without running it when the first raises" do
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job).and_raise(StandardError, "boom")

        expect { perform_job }.to raise_error(StandardError, "boom")

        expect(::Edify::Etl::ImportManager).not_to have_received(:perform!).with(households_job)
        expect(households_job.reload).to be_failed
        expect(households_job.parsed_errors).to eq([described_class::CRASHED_MESSAGE])
      end

      it "fails the next import without running it when the first saves some rows and then raises" do
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job) do
          individuals_job.update!(succeeded_count: 50)
          raise StandardError, "boom"
        end

        expect { perform_job }.to raise_error(StandardError, "boom")

        expect(::Edify::Etl::ImportManager).not_to have_received(:perform!).with(households_job)
        expect(households_job.reload).to be_failed
        expect(households_job.parsed_errors).to eq([described_class::CRASHED_MESSAGE])
      end

      it "re-raises the first import's error when it raises and the next has been deleted" do
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job).and_raise(StandardError, "boom")
        households_job.destroy!

        expect { perform_job }.to raise_error(StandardError, "boom")
      end

      it "runs the first import and skips the next when the next has been deleted" do
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job) do
          individuals_job.update!(status: :finished, succeeded_count: 1)
        end
        households_job.destroy!

        expect { perform_job }.not_to raise_error

        expect(::Edify::Etl::ImportManager).to have_received(:perform!).once
        expect(::Edify::Etl::ImportManager).to have_received(:perform!).with(individuals_job)
      end
    end

    describe "the pasted text" do
      let(:unit) { units(:sunny_hills) }
      let(:individuals_job) { unit.import_jobs.create!(kind: :individuals, status: :waiting, data_string: "Members") }
      let(:households_job) { unit.import_jobs.create!(kind: :households, status: :waiting, data_string: "Households") }
      let(:perform_job) { subject.perform(import_job: individuals_job, next_import_job_id: households_job.id) }

      def finish_individuals(saved:)
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job) do
          expect(individuals_job.data_string).to eq("Members")
          individuals_job.update!(status: saved.zero? ? :failed : :finished, succeeded_count: saved)
        end
      end

      def expect_files_deleted(&)
        files = [individuals_job, households_job].map { it.raw_data.blob }
        perform_enqueued_jobs(&)

        [individuals_job, households_job].each { expect(ImportJob.find(it.id).raw_data).not_to be_attached }
        expect(ActiveStorage::Blob.where(id: files.map(&:id))).to be_empty
        expect(files.map { it.service.exist?(it.key) }).to eq([false, false])
      end

      it "is deleted, file and all, after both imports run" do
        finish_individuals(saved: 200)
        expect_files_deleted { perform_job }
      end

      it "is deleted when the first import saves no one, so the next doesn't run" do
        finish_individuals(saved: 0)
        expect_files_deleted { perform_job }
      end

      it "is deleted when the first import raises" do
        allow(::Edify::Etl::ImportManager).to receive(:perform!).with(individuals_job).and_raise(StandardError, "boom")
        expect_files_deleted { expect { perform_job }.to raise_error(StandardError, "boom") }
      end
    end
  end
end
